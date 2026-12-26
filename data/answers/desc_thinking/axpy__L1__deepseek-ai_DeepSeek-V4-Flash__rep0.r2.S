/* axpy: y[i] += a * x[i] for i in [0, n) */
    .text
    .globl axpy
    .type axpy, @function
axpy:
    /* System V: rdi=n, xmm0=a, rsi=x, rdx=y */
    test    %rdi, %rdi
    jle     .Ldone             /* n <= 0 -> return */

    /* Handle small n (n < 4) with scalar path */
    cmp     $4, %rdi
    jl      .Lscalar_entire

    /* Vectorized path: process 4 doubles per iteration (SSE2) */
    mov     %rdi, %rcx
    and     $-4, %rcx          /* n rounded down to multiple of 4 */
    xor     %r8, %r8           /* index i */

.Lloop4:
    movupd  (%rsi,%r8,8), %xmm2   /* x[i:i+3] */
    movupd  (%rdx,%r8,8), %xmm3   /* y[i:i+3] */
    mulpd   %xmm0, %xmm2          /* x[i]*a */
    addpd   %xmm2, %xmm3          /* y[i]+a*x[i] */
    movupd  %xmm3, (%rdx,%r8,8)   /* store back */
    add     $4, %r8
    cmp     %rcx, %r8
    jl      .Lloop4

    /* Handle remainder: n % 4 in rcx */
    mov     %rdi, %rcx
    and     $3, %rcx              /* remainder n % 4 */
    jz      .Ldone

    /* scalar loop for remainder, starting at index r8 (= (n-rem)) */
.Lloop1:
    movsd   (%rsi,%r8,8), %xmm5   /* x[i] */
    movsd   (%rdx,%r8,8), %xmm6   /* y[i] */
    mulsd   %xmm0, %xmm5          /* a*x[i] */
    addsd   %xmm5, %xmm6          /* y[i]+a*x[i] */
    movsd   %xmm6, (%rdx,%r8,8)   /* store */
    inc     %r8
    cmp     %rdi, %r8
    jl      .Lloop1
    ret

.Lscalar_entire:
    /* n < 4: scalar loop from 0 */
    xor     %r8, %r8
.Lloop1_scalar_entire:
    movsd   (%rsi,%r8,8), %xmm5   /* x[i] */
    movsd   (%rdx,%r8,8), %xmm6   /* y[i] */
    mulsd   %xmm0, %xmm5          /* a*x[i] */
    addsd   %xmm5, %xmm6          /* y[i]+a*x[i] */
    movsd   %xmm6, (%rdx,%r8,8)   /* store */
    inc     %r8
    cmp     %rdi, %r8
    jl      .Lloop1_scalar_entire

.Ldone:
    ret
    .size axpy, .-axpy
