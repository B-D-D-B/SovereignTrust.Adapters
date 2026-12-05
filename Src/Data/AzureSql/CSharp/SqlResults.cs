using System;
using System.Collections;
using System.Collections.Generic;
using System.Data.Common;
using System.Data.SqlTypes;
using System.Globalization;
using System.Linq;
using System.Numerics;
using Microsoft.Data.SqlClient;
using V = SovereignTrust.Foundation.Utilities.Values.NativeValues;
using static SovereignTrust.Adapters.Data.DataValues;

namespace SovereignTrust.Adapters.Data;
internal static class SqlResults
{
    internal static object Value(object value)
    {
        value=V.Unwrap(value);
        if(value==null || value is DBNull || value is INullable n && n.IsNull)return null;
        if(value is SqlDecimal sd)return sd.ToString();
        if(value is byte[] bytes)return Convert.ToBase64String(bytes);
        if(value is DateTime dt)return (dt.Kind==DateTimeKind.Unspecified?DateTime.SpecifyKind(dt,DateTimeKind.Utc):dt.ToUniversalTime()).ToString("o",CultureInfo.InvariantCulture);
        if(value is DateTimeOffset offset)return offset.ToUniversalTime().ToString("o",CultureInfo.InvariantCulture);
        if(value is decimal dec)return dec.ToString(CultureInfo.InvariantCulture);
        if(value is BigInteger big)return big>9007199254740991L || big< -9007199254740991L?big.ToString(CultureInfo.InvariantCulture):(object)(long)big;
        if(value is long or ulong or int or uint or short or ushort or byte or sbyte) {decimal num=Convert.ToDecimal(value,CultureInfo.InvariantCulture);return num>9007199254740991L || num< -9007199254740991L?Convert.ToString(value,CultureInfo.InvariantCulture):value;}
        if(value is Guid id)return id.ToString("D").ToLowerInvariant();
        if(value is TimeSpan span)return System.Xml.XmlConvert.ToString(span);
        if(value is DateOnly date)return date.ToString("yyyy-MM-dd",CultureInfo.InvariantCulture);
        if(value is TimeOnly time)return time.ToString("HH:mm:ss.fffffff",CultureInfo.InvariantCulture);
        if(value is double d && !double.IsFinite(d))return d.ToString(CultureInfo.InvariantCulture);
        if(value is float f && !float.IsFinite(f))return f.ToString(CultureInfo.InvariantCulture);
        if(Structured(value))return V.Members(value).ToDictionary(p=>p.Key,p=>Value(p.Value),StringComparer.Ordinal);
        if(value is IEnumerable sequence && value is not string)return sequence.Cast<object>().Select(Value).ToArray();
        if(value is string or bool or double or float or char)return value;
        throw new ArgumentException("Azure SQL result contains an unsupported value type.");
    }
    internal static object Output(DbCommand command)
    {
        var output=new Dictionary<string,object>(StringComparer.Ordinal);
        foreach(SqlParameter p in command.Parameters)if(p.Direction!=System.Data.ParameterDirection.Input)output.Add(p.ParameterName,Value(p.SqlDbType==System.Data.SqlDbType.Decimal?p.SqlValue:p.Value));
        return output;
    }
    internal static string TypeName(Type type)=>type==typeof(short)?"smallint":type==typeof(int)?"int":type==typeof(long)?"bigint":type==typeof(ushort)?"int":type==typeof(uint)?"bigint":type==typeof(ulong)?"decimal":type==typeof(bool)?"bit":type==typeof(byte)?"tinyint":type==typeof(decimal)?"decimal":type==typeof(double)?"float":type==typeof(float)?"real":type==typeof(DateTime)?"datetime2":type==typeof(DateTimeOffset)?"datetimeoffset":type==typeof(Guid)?"uniqueidentifier":type==typeof(byte[])?"varbinary":"nvarchar";
    static object[] Read(DbDataReader reader)
    {
        var sets=new List<object>();int index=0;
        do {
            var schema=reader.GetColumnSchema();var reserved=new HashSet<string>(StringComparer.OrdinalIgnoreCase);var assigned=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            var names=new string[reader.FieldCount];var types=new string[reader.FieldCount];var columns=new List<object>();
            for(int i=0;i<reader.FieldCount;i++){var s=reader.GetName(i);if(!string.IsNullOrWhiteSpace(s))reserved.Add(s);}
            for(int i=0;i<reader.FieldCount;i++) {
                var source=reader.GetName(i);string name=source;
                if(string.IsNullOrWhiteSpace(source)||!assigned.Add(source)){string basis=string.IsNullOrWhiteSpace(source)?"Column"+(i+1):source;name=basis;int suffix=2;while(reserved.Contains(name)||assigned.Contains(name))name=basis+"_"+suffix++;assigned.Add(name);}
                names[i]=name;var col=schema[i];types[i]=string.IsNullOrWhiteSpace(col.DataTypeName)?TypeName(reader.GetFieldType(i)):col.DataTypeName;
                columns.Add(D("Name",name,"SourceName",source,"Type",types[i],"Ordinal",i,"AllowDBNull",col.AllowDBNull,"Precision",col.NumericPrecision,"Scale",col.NumericScale));
            }
            var rows=new List<object>();
            while(reader.Read()) {
                var row=new Dictionary<string,object>(StringComparer.Ordinal);
                for(int i=0;i<reader.FieldCount;i++) {
                    object value;
                    if(types[i].Equals("decimal",StringComparison.OrdinalIgnoreCase)||types[i].Equals("numeric",StringComparison.OrdinalIgnoreCase))value=reader.IsDBNull(i)?DBNull.Value:reader is SqlDataReader sql?sql.GetSqlDecimal(i):reader.GetProviderSpecificValue(i);
                    else if(types[i].Equals("sql_variant",StringComparison.OrdinalIgnoreCase)){var pv=reader.IsDBNull(i)?DBNull.Value:reader.GetProviderSpecificValue(i);value=pv is SqlDecimal || pv is DBNull?pv:reader.GetValue(i);}
                    else value=reader.GetValue(i);
                    row.Add(names[i],Value(value));
                }
                rows.Add(row);
            }
            sets.Add(D("Name",index++==0?"Table":"Table"+index,"Columns",columns.ToArray(),"Rows",rows.ToArray()));
        }while(reader.NextResult());
        return sets.ToArray();
    }
    internal static string Reader(DbCommand command,string operation)
    {
        DbDataReader reader=null;Exception failure=null;object[] sets=null;int affected=-1;
        try {reader=command.ExecuteReader()??throw new InvalidOperationException("No reader.");sets=Read(reader);affected=reader.RecordsAffected;}
        catch(Exception e){failure=e;throw;}
        finally{if(reader!=null)try{reader.Dispose();}catch{if(failure==null)throw;}}
        return Envelope(operation,affected,Output(command),sets);
    }
    internal static string Envelope(string operation,int affected,object output,object[] sets)=>AzureSqlJsonResult.Convert(operation,D("RowsAffected",affected==-1?null:(object)affected,"OutputParameters",output,"ResultSets",sets));
}
