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
    jl      .Lscalar

    /* Vectorized path: process 4 doubles per iteration (SSE2) */
    mov     %rdi, %rcx         /* remaining n */
    shr     $2, %rcx           /* number of 4-element chunks */
    shl     $4, %rcx           /* byte offset for 4*n */
    add     %rdi, %rcx         /* don't need this, we'll use index */
    /* Actually simpler: process 4 at a time using float* indexing */
    mov     %rdi, %rcx
    and     $-4, %rcx          /* n rounded down to multiple of 4 */
    xor     %r8, %r8           /* index i */
    movapd  %xmm0, %xmm1       /* xmm1 = {a,a,a,a} (only needed for AVX; SSE2 we'll duplicate later) */

    /* We'll use SSE2: load x[i..i+3], multiply by a, add y[i..i+3] */
.Lloop4:
    movupd  (%rsi,%r8,8), %xmm2   /* x[i:i+3] */
    movupd  (%rdx,%r8,8), %xmm3   /* y[i:i+3] */
    mulpd   %xmm0, %xmm2          /* x[i]*a */
    addpd   %xmm2, %xmm3          /* y[i]+a*x[i] */
    movupd  %xmm3, (%rdx,%r8,8)   /* store back */
    add     $4, %r8
    cmp     %rcx, %r8
    jl      .Lloop4

    /* Handle remainder */
    mov     %rdi, %rcx
    and     $3, %rcx              /* remainder n % 4 */
    jz      .Ldone

.Lscalar:
    /* scalar loop for remainder (or entire if n<4) */
    xor     %r8, %r8
    movsd   %xmm0, %xmm4          /* keep a in xmm4 */
.Lloop1:
    movsd   (%rsi,%r8,8), %xmm5   /* x[i] */
    movsd   (%rdx,%r8,8), %xmm6   /* y[i] */
    mulsd   %xmm4, %xmm5          /* a*x[i] */
    addsd   %xmm5, %xmm6          /* y[i]+a*x[i] */
    movsd   %xmm6, (%rdx,%r8,8)   /* store */
    inc     %r8
    cmp     %rdi, %r8
    jl      .Lloop1

.Ldone:
    ret
    .size axpy, .-axpy
