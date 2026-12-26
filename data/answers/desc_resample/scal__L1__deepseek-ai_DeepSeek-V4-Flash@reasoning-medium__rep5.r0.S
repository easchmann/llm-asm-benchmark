/* scal: void scal(long n, double a, double *x)  */
/* Updates x[i] = a * x[i] for i = 0..n-1      */
/* Uses AVX2 to process 4 doubles at a time     */

    .text
    .globl scal
    .type scal, @function

scal:
    test    %rdi, %rdi          /* if n == 0, return */
    jz      .Ldone

    mov     %rdi, %rcx          /* rcx = n (counter)      */
    vbroadcastsd %xmm0, %ymm1   /* ymm1 = [a, a, a, a]    */

.Lloop4:
    cmp     $4, %rcx            /* while (rcx >= 4)        */
    jl      .Ltail
    vmovupd (%rsi), %ymm0       /* load 4 doubles          */
    vmulpd  %ymm1, %ymm0, %ymm0 /* multiply by a           */
    vmovupd %ymm0, (%rsi)       /* store back              */
    add     $32, %rsi           /* advance by 4 doubles    */
    sub     $4, %rcx            /* decrement counter by 4  */
    jmp     .Lloop4

.Ltail:
    test    %rcx, %rcx          /* handle remaining elements (1-3) */
    jz      .Ldone
.Lscalar:
    movsd   (%rsi), %xmm2       /* load one double         */
    mulsd   %xmm0, %xmm2        /* multiply by a           */
    movsd   %xmm2, (%rsi)       /* store                   */
    add     $8, %rsi
    dec     %rcx
    jnz     .Lscalar

.Ldone:
    vzeroupper                  /* clean up AVX state      */
    ret

.size scal, .-scal
