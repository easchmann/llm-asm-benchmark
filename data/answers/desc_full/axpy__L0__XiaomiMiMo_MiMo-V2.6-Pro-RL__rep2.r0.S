    .text
    .globl axpy
    .type axpy, @function
axpy:
    /* %rdi = n, %xmm0 = a, %rsi = x, %rdx = y                     */

    /* broadcast a into all lanes of ymm1 (xmm1 = (a, a))            */
    vbroadcastsd %xmm0, %ymm1

    xorq    %rcx, %rcx              /* i = 0                          */
    movq    %rdi, %r8               /* number of 4-wide iterations    */
    shrq    $2, %r8
    jz      .Ltail

    .align 16
.Lloop4:
    vmulpd  (%rsi,%rcx,8), %ymm1, %ymm2   /* ymm2 = a * x[i..i+3]   */
    vaddpd  (%rdx,%rcx,8), %ymm2, %ymm2   /* ymm2 += y[i..i+3]      */
    vmovupd %ymm2, (%rdx,%rcx,8)          /* y[i..i+3] = ymm2       */
    addq    $4, %rcx
    decq    %r8
    jnz     .Lloop4

.Ltail:
    movq    %rdi, %r8
    andq    $3, %r8                 /* remaining elements count       */
    jz      .Ldone
    cmpq    $2, %r8
    jb      .Lone                   /* exactly 1 element left         */

    /* two wide element(s)                                          */
    vmulpd  (%rsi,%rcx,8), %xmm1, %xmm2   /* xmm2 = a * x[i],x[i+1] */
    vaddpd  (%rdx,%rcx,8), %xmm2, %xmm2   /* xmm2 += y[i],y[i+1]    */
    vmovupd %xmm2, (%rdx,%rcx,8)
    addq    $2, %rcx

.Lone:
    cmpq    %rdi, %rcx
    jae     .Ldone                  /* nothing left                   */

    /* single element                                               */
    vmulsd  (%rsi,%rcx,8), %xmm1, %xmm2   /* xmm2 = a * x[i]        */
    vaddsd  (%rdx,%rcx,8), %xmm2, %xmm2   /* xmm2 += y[i]           */
    vmovsd  %xmm2, (%rdx,%rcx,8)

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
