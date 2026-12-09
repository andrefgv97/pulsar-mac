/*
  Reglas propias de Púlsar.

  EICAR es el archivo de prueba estándar de todos los antivirus: no hace nada, solo sirve para comprobar que el
  antivirus lo detecta. https://www.eicar.org/download-anti-malware-testfile/
*/

rule Pulsar_Prueba_EICAR
{
    meta:
        description = "Archivo de prueba EICAR (inofensivo)"
        severity = 10
    strings:
        $eicar = "X5O!P%@AP[4\\PZX54(P^)7CC)7}$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*"
    condition:
        $eicar at 0 and filesize < 128
}

rule Pulsar_Prueba_Interna
{
    meta:
        description = "Archivo de prueba de Púlsar (inofensivo)"
        severity = 10
    strings:
        $marca = "PULSAR-PRUEBA-ANTIVIRUS-7f3a9c1e"
    condition:
        $marca
}
