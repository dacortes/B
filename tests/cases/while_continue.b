/* TEST: expected_exit=12 */
main(){auto i,s; i=0; s=0; while(i<6){i++; if(i==3) continue; s=s+i;} return(s);}
