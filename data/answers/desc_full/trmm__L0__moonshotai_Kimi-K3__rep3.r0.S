/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B   (System V ABI)
 *
 * B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Vectorized over j (4 doubles/ymm).  The k accumulation is kept in
 * ascending-k order into a single accumulator, matching the reference
 * evaluation order exactly.
 */
    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm4        /* all lanes = alpha */

    movq    %rsi, %r9
    shlq    $3, %r9                  /* r9  = 8*n = B row stride (bytes) */
    movq    %rdi, %r11
    shlq    $3, %r11                 /* r11 = 8*m = A row stride (bytes) */

    movq    %rsi, %r15
    andq    $-4, %r15
    shlq    $3, %r15                 /* r15 = 8*(n & ~3) = vector j limit */

    xorl    %r8d, %r8d               /* r8  = i = 0 */
    movq    %rcx, %r10               /* r10 = &B[i][0] */
    leaq    (%rdx,%r11), %rbx        /* rbx = &A[i+1][i]  (i = 0) */
    leaq    -1(%rdi), %rbp           /* rbp = k count = m - 1 - i */

.Li_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    xorl    %eax, %eax               /* j offset in bytes = 0 */

    /* ---- vector loop over j, 4 doubles at a time ---- */
.Lvec_j:
    cmpq    %r15, %rax
    jge     .Lscalar_j
    vmovupd (%r10,%rax), %ymm0       /* acc = B[i][j..j+3] */
    movq    %rbx, %r12               /* r12 = &A[k][i], k starts at i+1 */
    leaq    (%r10,%r9), %r13
    addq    %rax, %r13               /* r13 = &B[k][j] */
    movq    %rbp, %r14
    testq   %r14, %r14
    jz      .Lvec_fin
.Lvec_k:
    vbroadcastsd (%r12), %ymm1       /* A[k][i] */
    vmulpd  (%r13), %ymm1, %ymm1     /* A[k][i] * B[k][j..j+3] */
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    %r11, %r12               /* next A row */
    addq    %r9, %r13                /* next B row */
    decq    %r14
    jnz     .Lvec_k
.Lvec_fin:
    vmulpd  %ymm4, %ymm0, %ymm0      /* * alpha */
    vmovupd %ymm0, (%r10,%rax)
    addq    $32, %rax
    jmp     .Lvec_j

    /* ---- scalar loop over remaining j ---- */
.Lscalar_j:
    cmpq    %r9, %rax
    jge     .Lrow_done
    vmovsd  (%r10,%rax), %xmm0       /* acc = B[i][j] */
    movq    %rbx, %r12
    leaq    (%r10,%r9), %r13
    addq    %rax, %r13
    movq    %rbp, %r14
    testq   %r14, %r14
    jz      .Lscalar_fin
.Lscalar_k:
    vmovsd  (%r12), %xmm1
    vmulsd  (%r13), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r11, %r12
    addq    %r9, %r13
    decq    %r14
    jnz     .Lscalar_k
.Lscalar_fin:
    vmulsd  %xmm4, %xmm0, %xmm0      /* * alpha */
    vmovsd  %xmm0, (%r10,%rax)
    addq    $8, %rax
    jmp     .Lscalar_j

.Lrow_done:
    incq    %r8
    addq    %r9, %r10                /* &B[i+1][0] */
    leaq    8(%rbx,%r11), %rbx       /* &A[i+2][i+1] = &A[i+1][i] + (m+1)*/
    decq    %rbp
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
