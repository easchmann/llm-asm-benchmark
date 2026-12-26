    .globl scal
    .type scal, @function
scal:
    /*
     * System V calling convention for x86-64:
     *   long n       -> %rdi
     *   double a     -> %xmm0
     *   double *x    -> %rsi
     */
    
    movq    %rdi, %rcx        /* rcx = n (loop counter) */
    movapd  %xmm0, %xmm1      /* xmm1 = a */
    
    testq   %rcx, %rcx
    je      .Ldone
    
.Lloop:
    mulsd   (%rsi), %xmm1     /* xmm1 = a * x[i] */
    movsd   %xmm1, (%rsi)     /* x[i] = result */
    addq    $8, %rsi          /* x += 8 */
    decq    %rcx
    jnz     .Lloop
    
.Ldone:
    ret
    
    .size scal, .-scal
