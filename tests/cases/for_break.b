/* TEST: expected_exit=3 */
main(){auto i,s; s=0; for(i=0;i<5;i++){if(i==3) break; s=s+i;} return(s);}
