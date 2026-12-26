/* trmm: B = alpha * L * B, L unit lower triangular (only A[k*m+i], k>i used)
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Strategy: for each row i, walk j in blocks of 8 / 4 / 1 doubles.
 * Accumulators start at B[i][j..] and, for k = i+1..m-1, add
 * broadcast(A[k*m+i]) * B[k*n + j..].  The k-order per element matches the C
 * code.  Finally multiply by alpha and store back.  Works for all m,n >= 1.
 */
    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm15      /* alpha in all 4 lanes (AVX2) */

    movq    %rsi, %r8
    shlq    $3, %r8                 /* r8  = n*8 = B row stride (bytes) */
    movq    %rdi, %r9
    shlq    $3, %r9                 /* r9  = m*8 = A column stride (bytes) */

    movq    %rcx, %r10              /* r10 = &B[i*n]        (row i of B) */
    leaq    (%rdx,%r9), %r11        /* r11 = &A[(i+1)*m+i]  for i = 0 */
    leaq    -1(%rdi), %r14          /* r14 = m-1-i = inner k trip count */
    xorl    %r15d, %r15d            /* r15 = i = 0 */

.Lrow_loop:
    xorl    %ebx, %ebx              /* j byte-offset within the row */

    /* ---------------- 8 doubles at a time ---------------- */
.Lj8_loop:
    leaq    64(%rbx), %rax
    cmpq    %rax, %r8
    jl      .Lj8_done
    vmovupd (%r10,%rbx), %ymm2      /* acc  = B[i][j+0..3] */
    vmovupd 32(%r10,%rbx), %ymm3    /* acc2 = B[i][j+4..7] */
    movq    %r11, %r12              /* Aptr = &A[(i+1)*m+i] */
    leaq    (%r10,%r8), %rdx        /* Bptr = &B[(i+1)*n+j] */
    addq    %rbx, %rdx
    movq    %r14, %rcx              /* k counter */
    testq   %rcx, %rcx
    jz      .Lj8_store
.Lk8_loop:
    vbroadcastsd (%r12), %ymm4      /* A[k*m+i] */
    vmovupd (%rdx), %ymm6
    vmovupd 32(%rdx), %ymm7
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    %r9, %r12               /* k++ : A column stride */
    addq    %r8, %rdx               /* k++ : B row stride */
    decq    %rcx
    jnz     .Lk8_loop
.Lj8_store:
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm2, (%r10,%rbx)
    vmovupd %ymm3, 32(%r10,%rbx)
    addq    $64, %rbx
    jmp     .Lj8_loop
.Lj8_done:

    /* ---------------- 4 doubles at a time ---------------- */
.Lj4_loop:
    leaq    32(%rbx), %rax
    cmpq    %rax, %r8
    jl      .Lj4_done
    vmovupd (%r10,%rbx), %ymm2
    movq    %r11, %r12
    leaq    (%r10,%r8), %rdx
    addq    %rbx, %rdx
    movq    %r14, %rcx
    testq   %rcx, %rcx
    jz      .Lj4_store
.Lk4_loop:
    vbroadcastsd (%r12), %ymm4
    vmovupd (%rdx), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    addq    %r9, %r12
    addq    %r8, %rdx
    decq    %rcx
    jnz     .Lk4_loop
.Lj4_store:
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rbx)
    addq    $32, %rbx
    jmp     .Lj4_loop
.Lj4_done:

    /* ---------------- scalar tail ---------------- */
.Lj1_loop:
    cmpq    %rbx, %r8
    jle     .Lrow_next
    vmovsd  (%r10,%rbx), %xmm2      /* acc = B[i][j] */
    movq    %r11, %r12
    leaq    (%r10,%r8), %rdx
    addq    %rbx, %rdx
    movq    %r14, %rcx
    testq   %rcx, %rcx
    jz      .Lj1_store
.Lk1_loop:
    vmovsd  (%rdx), %xmm3           /* B[k*n+j] */
    vmulsd  (%r12), %xmm3, %xmm3    /* * A[k*m+i] */
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    %r9, %r12
    addq    %r8, %rdx
    decq    %rcx
    jnz     .Lk1_loop
.Lj1_store:
    vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * acc */
    vmovsd  %xmm2, (%r10,%rbx)
    addq    $8, %rbx
    jmp     .Lj1_loop

.Lrow_next:
    addq    %r8, %r10               /* next row of B */
    leaq    8(%r11,%r9), %r11       /* Astart += (m+1)*8 */
    decq    %r14                    /* one fewer k term next row */
    incq    %r15
    cmpq    %rdi, %r15
    jb      .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r12
    popq    %rbx
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
