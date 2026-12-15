/* TEST: expected_exit=12 */
main(){auto i,s; s=0; for(i=0;i<6;i++){if(i==3) continue; s=s+i;} return(s);}
