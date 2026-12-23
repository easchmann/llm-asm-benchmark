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

    /* Handle remainder */
    mov     %rdi, %rcx
    and     $3, %rcx              /* remainder n % 4 */
    jz      .Ldone

.Lscalar:
    /* scalar loop for remainder (or entire if n<4) */
    xor     %r8, %r8
    /* if we came from vector path, rcx already has remainder, so start from there */
    cmpq    $0, %rcx
    jne     .Lscalar_setup
    mov     %rdi, %rcx           /* n if we skipped vector path */
.Lscalar_setup:
    /* r8 = (n - rcx) is the starting index for remainder */
    sub     %rcx, %r8
    /* If we came from scalar-only path, r8 = 0 */
    test    %rdi, %rdi
    jle     .Ldone
    cmpq    $4, %rdi
    jge     .Lscalar_from_vector
    xor     %r8, %r8
.Lscalar_from_vector:
    /* r8 already set correctly */
.Lloop1:
    movsd   (%rsi,%r8,8), %xmm5   /* x[i] */
    movsd   (%rdx,%r8,8), %xmm6   /* y[i] */
    mulsd   %xmm0, %xmm5          /* a*x[i] */
    addsd   %xmm5, %xmm6          /* y[i]+a*x[i] */
    movsd   %xmm6, (%rdx,%r8,8)   /* store */
    inc     %r8
    cmp     %rdi, %r8
    jl      .Lloop1

.Ldone:
    ret
    .size axpy, .-axpy
