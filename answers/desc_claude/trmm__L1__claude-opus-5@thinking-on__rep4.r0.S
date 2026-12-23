/* trmm: B <- alpha * (unit-lower-triangular A)^T-style update
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * for i = 0 .. m-1:
 *   for j = 0 .. n-1:
 *     B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Rows below i are untouched when row i is processed (i increasing),
 * so the in-place update is safe.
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

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm15      /* alpha in all lanes */

    movq    %rsi, %r10
    shlq    $3, %r10                /* r10 = n*8  (B row stride, bytes) */
    movq    %rdi, %r11
    shlq    $3, %r11                /* r11 = m*8  (A row stride, bytes) */

    xorq    %r8, %r8                /* i = 0 */
    movq    %rcx, %r9               /* r9 = &B[i][0] */
    movq    %rdx, %r12
    addq    %r11, %r12              /* r12 = &A[i+1][i] = A + m*8 for i=0 */
    movq    %rdi, %r13
    decq    %r13                    /* r13 = m-1-i  (number of k iterations) */

/* ---------------- loop over rows i ---------------- */
.Lrow_loop:
    movq    %r9, %rbx               /* rbx = current element ptr in row i */
    movq    %r9, %rbp
    addq    %r10, %rbp              /* rbp = one past end of row i */

/* ------- 8 columns at a time ------- */
.Lc8:
    movq    %rbp, %rcx
    subq    %rbx, %rcx
    cmpq    $64, %rcx
    jl      .Lc4_check

    vmovupd (%rbx), %ymm0
    vmovupd 32(%rbx), %ymm1
    testq   %r13, %r13
    jle     .Lc8_store

    movq    %r12, %rax              /* pA = &A[i+1][i] */
    movq    %rbx, %rcx
    addq    %r10, %rcx              /* pB = &B[i+1][j] */
    movq    %r13, %r14
.Lk8:
    vbroadcastsd (%rax), %ymm2
    vmulpd  (%rcx), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  32(%rcx), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    %r11, %rax
    addq    %r10, %rcx
    decq    %r14
    jnz     .Lk8
.Lc8_store:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%rbx)
    vmovupd %ymm1, 32(%rbx)
    addq    $64, %rbx
    jmp     .Lc8

/* ------- 4 columns ------- */
.Lc4_check:
    cmpq    $32, %rcx
    jl      .Lc1

    vmovupd (%rbx), %ymm0
    testq   %r13, %r13
    jle     .Lc4_store

    movq    %r12, %rax
    movq    %rbx, %rcx
    addq    %r10, %rcx
    movq    %r13, %r14
.Lk4:
    vbroadcastsd (%rax), %ymm2
    vmulpd  (%rcx), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    %r11, %rax
    addq    %r10, %rcx
    decq    %r14
    jnz     .Lk4
.Lc4_store:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)
    addq    $32, %rbx

/* ------- remaining single columns ------- */
.Lc1:
    cmpq    %rbp, %rbx
    jae     .Lrow_next

    vmovsd  (%rbx), %xmm0
    testq   %r13, %r13
    jle     .Lc1_store

    movq    %r12, %rax
    movq    %rbx, %rcx
    addq    %r10, %rcx
    movq    %r13, %r14
.Lk1:
    vmovsd  (%rax), %xmm2
    vmulsd  (%rcx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    %r11, %rax
    addq    %r10, %rcx
    decq    %r14
    jnz     .Lk1
.Lc1_store:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)
    addq    $8, %rbx
    jmp     .Lc1

/* ---------------- next row ---------------- */
.Lrow_next:
    addq    %r10, %r9               /* B row pointer += n*8 */
    addq    %r11, %r12              /* A[i+1][i] -> A[i+2][i+1] */
    addq    $8, %r12
    decq    %r13
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow_loop

    vzeroupper
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
