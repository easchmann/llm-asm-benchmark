/* gemm: C = beta*C + alpha*A*B  (row-major)
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * rdi = ni, rsi = nj, rdx = nk,
 * xmm0 = alpha, xmm1 = beta,
 * rcx = C, r8 = A, r9 = B
 *
 * call-id: 963568
 */

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm15          /* alpha in all lanes */
    vbroadcastsd %xmm1, %ymm14          /* beta  in all lanes */

    movq    %rsi, %r12
    shlq    $3, %r12                    /* r12 = nj*8 : row stride of C and B */
    movq    %rdx, %r13
    shlq    $3, %r13                    /* r13 = nk*8 : row stride of A       */

    testq   %rdx, %rdx
    jle     .Lbeta_only                 /* nk <= 0 : only scale C by beta     */

/* ---------------- main i loop ---------------- */
.Li_loop:
    xorq    %r10, %r10                  /* r10 = byte offset of j within row  */

/* ---- blocks of 16 doubles (4 ymm) ---- */
.Lj16:
    leaq    128(%r10), %r15
    cmpq    %r12, %r15
    jg      .Lj4
    vmulpd  (%rcx,%r10), %ymm14, %ymm0
    vmulpd  32(%rcx,%r10), %ymm14, %ymm1
    vmulpd  64(%rcx,%r10), %ymm14, %ymm2
    vmulpd  96(%rcx,%r10), %ymm14, %ymm3
    leaq    (%r9,%r10), %rax            /* B + j*8          */
    movq    %r8, %rbx                   /* &A[i*nk + 0]     */
    movq    %rdx, %r14                  /* k counter        */
.Lk16:
    vbroadcastsd (%rbx), %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4        /* a = alpha*A[i*nk+k] */
    vmulpd  (%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%rax), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  64(%rax), %ymm4, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  96(%rax), %ymm4, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3
    addq    $8, %rbx
    addq    %r12, %rax
    decq    %r14
    jnz     .Lk16
    vmovupd %ymm0, (%rcx,%r10)
    vmovupd %ymm1, 32(%rcx,%r10)
    vmovupd %ymm2, 64(%rcx,%r10)
    vmovupd %ymm3, 96(%rcx,%r10)
    movq    %r15, %r10
    jmp     .Lj16

/* ---- blocks of 4 doubles (1 ymm) ---- */
.Lj4:
    leaq    32(%r10), %r15
    cmpq    %r12, %r15
    jg      .Lj1
    vmulpd  (%rcx,%r10), %ymm14, %ymm0
    leaq    (%r9,%r10), %rax
    movq    %r8, %rbx
    movq    %rdx, %r14
.Lk4:
    vbroadcastsd (%rbx), %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  (%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    $8, %rbx
    addq    %r12, %rax
    decq    %r14
    jnz     .Lk4
    vmovupd %ymm0, (%rcx,%r10)
    movq    %r15, %r10
    jmp     .Lj4

/* ---- scalar tail ---- */
.Lj1:
    cmpq    %r12, %r10
    jge     .Li_next
    vmulsd  (%rcx,%r10), %xmm14, %xmm0
    leaq    (%r9,%r10), %rax
    movq    %r8, %rbx
    movq    %rdx, %r14
.Lk1:
    vmovsd  (%rbx), %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vmulsd  (%rax), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    $8, %rbx
    addq    %r12, %rax
    decq    %r14
    jnz     .Lk1
    vmovsd  %xmm0, (%rcx,%r10)
    addq    $8, %r10
    jmp     .Lj1

.Li_next:
    addq    %r12, %rcx                  /* next C row */
    addq    %r13, %r8                   /* next A row */
    decq    %rdi
    jnz     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* nk <= 0 : C = beta*C over all ni*nj contiguous elements */
.Lbeta_only:
    movq    %rdi, %rax
    imulq   %rsi, %rax                  /* total elements */
    xorq    %r10, %r10
.Lbo_loop:
    cmpq    %rax, %r10
    jge     .Ldone
    vmulsd  (%rcx,%r10,8), %xmm14, %xmm0
    vmovsd  %xmm0, (%rcx,%r10,8)
    incq    %r10
    jmp     .Lbo_loop

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
