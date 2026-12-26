/* call-id: 345099
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 *   C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*B[k][j]
 *
 * Registers on entry:
 *   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 *
 * Strategy: 4 rows of C x 8 columns of C held in 8 ymm accumulators,
 * k is the innermost loop.  Row tails (ni % 4) are handled by clamping
 * the row indices of the block to the last valid row: duplicated rows
 * recompute exactly the same value and all C loads of a block precede
 * all C stores, so the duplicated stores are idempotent.
 * Column tails are handled by a 4-wide and a scalar kernel.
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

    .text
    .globl  gemm
    .type   gemm, @function

/* stack frame (relative to %rsp after the sub):
 *    0 : dA1    (byte offset from pA0 to row 1 of the block)
 *    8 : dA2
 *   16 : dA3
 *   24 : dC1    (byte offset from pC0 to row 1 of the block)
 *   32 : dC2
 *   40 : dC3
 *   48 : rem    (rows of C still to be processed)
 *   64 : alpha
 *   72 : beta
 *
 * persistent registers:
 *   rbx = pC0      pointer to C row i
 *   r15 = pA0      pointer to A row i
 *   r12 = nj
 *   r14 = nj*8     (row stride of C and of B, in bytes)
 *   rbp = nk*8     (row stride of A, in bytes)
 *   r9  = B
 *
 * per column-block:
 *   r11 = pCj      C + i*nj*8 + jb*8
 *   r13 = pBj      B + jb*8
 *   rdi = jrem
 *
 * inside the k loop:
 *   rax,rcx,rdx,rsi = A row pointers, r8 = B pointer, r10 = k counter
 */

gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $104, %rsp

    vmovsd  %xmm0, 64(%rsp)             /* alpha */
    vmovsd  %xmm1, 72(%rsp)             /* beta  */

    movq    %rsi, %r12                  /* nj            */
    leaq    0(,%rsi,8), %r14            /* strideC = nj*8 */
    leaq    0(,%rdx,8), %rbp            /* strideA = nk*8 */
    movq    %rcx, %rbx                  /* pC0 */
    movq    %r8,  %r15                  /* pA0 */
    movq    %rdi, 48(%rsp)              /* rem = ni */
    /* %r9 already holds B */

/* ---------------------------------------------------------------- */
.Li_loop:
    /* compute clamped row offsets for the 4 rows of this block */
    movq    48(%rsp), %rax
    decq    %rax                        /* t = rem-1 (>= 0) */

    movq    $1, %rcx
    cmpq    %rax, %rcx
    cmovgq  %rax, %rcx                  /* c1 = min(1,t) */
    movq    $2, %rdx
    cmpq    %rax, %rdx
    cmovgq  %rax, %rdx                  /* c2 = min(2,t) */
    movq    $3, %rsi
    cmpq    %rax, %rsi
    cmovgq  %rax, %rsi                  /* c3 = min(3,t) */

    movq    %rcx, %rdi
    imulq   %rbp, %rdi
    movq    %rdi, 0(%rsp)               /* dA1 */
    movq    %rdx, %rdi
    imulq   %rbp, %rdi
    movq    %rdi, 8(%rsp)               /* dA2 */
    movq    %rsi, %rdi
    imulq   %rbp, %rdi
    movq    %rdi, 16(%rsp)              /* dA3 */

    imulq   %r14, %rcx
    movq    %rcx, 24(%rsp)              /* dC1 */
    imulq   %r14, %rdx
    movq    %rdx, 32(%rsp)              /* dC2 */
    imulq   %r14, %rsi
    movq    %rsi, 40(%rsp)              /* dC3 */

    movq    %r12, %rdi                  /* jrem = nj */
    movq    %rbx, %r11                  /* pCj  = pC0 */
    movq    %r9,  %r13                  /* pBj  = B   */

/* ------------------------- 4 rows x 8 cols ----------------------- */
.Lj8_loop:
    cmpq    $8, %rdi
    jl      .Lj8_done

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    movq    %r15, %rax
    movq    %rax, %rcx
    addq    0(%rsp), %rcx
    movq    %rax, %rdx
    addq    8(%rsp), %rdx
    movq    %rax, %rsi
    addq    16(%rsp), %rsi
    movq    %r13, %r8
    movq    %rbp, %r10
    shrq    $3, %r10                    /* nk */

.Lk8:
    vmovupd (%r8), %ymm8
    vmovupd 32(%r8), %ymm9
    vbroadcastsd (%rax), %ymm10
    vbroadcastsd (%rcx), %ymm11
    vbroadcastsd (%rdx), %ymm12
    vbroadcastsd (%rsi), %ymm13

    vmulpd  %ymm8,  %ymm10, %ymm14
    vaddpd  %ymm14, %ymm0,  %ymm0
    vmulpd  %ymm9,  %ymm10, %ymm15
    vaddpd  %ymm15, %ymm1,  %ymm1
    vmulpd  %ymm8,  %ymm11, %ymm14
    vaddpd  %ymm14, %ymm2,  %ymm2
    vmulpd  %ymm9,  %ymm11, %ymm15
    vaddpd  %ymm15, %ymm3,  %ymm3
    vmulpd  %ymm8,  %ymm12, %ymm14
    vaddpd  %ymm14, %ymm4,  %ymm4
    vmulpd  %ymm9,  %ymm12, %ymm15
    vaddpd  %ymm15, %ymm5,  %ymm5
    vmulpd  %ymm8,  %ymm13, %ymm14
    vaddpd  %ymm14, %ymm6,  %ymm6
    vmulpd  %ymm9,  %ymm13, %ymm15
    vaddpd  %ymm15, %ymm7,  %ymm7

    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    addq    %r14, %r8
    decq    %r10
    jnz     .Lk8

    /* C = beta*C + alpha*acc  (all loads before all stores) */
    vbroadcastsd 64(%rsp), %ymm8
    vmulpd  %ymm8, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm3, %ymm3
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm8, %ymm5, %ymm5
    vmulpd  %ymm8, %ymm6, %ymm6
    vmulpd  %ymm8, %ymm7, %ymm7

    vbroadcastsd 72(%rsp), %ymm8
    movq    %r11, %rax
    movq    %rax, %rcx
    addq    24(%rsp), %rcx
    movq    %rax, %rdx
    addq    32(%rsp), %rdx
    movq    %rax, %rsi
    addq    40(%rsp), %rsi

    vmulpd  (%rax),   %ymm8,  %ymm9
    vaddpd  %ymm9,    %ymm0,  %ymm0
    vmulpd  32(%rax), %ymm8,  %ymm10
    vaddpd  %ymm10,   %ymm1,  %ymm1
    vmulpd  (%rcx),   %ymm8,  %ymm11
    vaddpd  %ymm11,   %ymm2,  %ymm2
    vmulpd  32(%rcx), %ymm8,  %ymm12
    vaddpd  %ymm12,   %ymm3,  %ymm3
    vmulpd  (%rdx),   %ymm8,  %ymm13
    vaddpd  %ymm13,   %ymm4,  %ymm4
    vmulpd  32(%rdx), %ymm8,  %ymm14
    vaddpd  %ymm14,   %ymm5,  %ymm5
    vmulpd  (%rsi),   %ymm8,  %ymm15
    vaddpd  %ymm15,   %ymm6,  %ymm6
    vmulpd  32(%rsi), %ymm8,  %ymm9
    vaddpd  %ymm9,    %ymm7,  %ymm7

    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, (%rcx)
    vmovupd %ymm3, 32(%rcx)
    vmovupd %ymm4, (%rdx)
    vmovupd %ymm5, 32(%rdx)
    vmovupd %ymm6, (%rsi)
    vmovupd %ymm7, 32(%rsi)

    addq    $64, %r11
    addq    $64, %r13
    subq    $8,  %rdi
    jmp     .Lj8_loop

/* ------------------------- 4 rows x 4 cols ----------------------- */
.Lj8_done:
    cmpq    $4, %rdi
    jl      .Lj1_check

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %r15, %rax
    movq    %rax, %rcx
    addq    0(%rsp), %rcx
    movq    %rax, %rdx
    addq    8(%rsp), %rdx
    movq    %rax, %rsi
    addq    16(%rsp), %rsi
    movq    %r13, %r8
    movq    %rbp, %r10
    shrq    $3, %r10

.Lk4:
    vmovupd (%r8), %ymm8
    vbroadcastsd (%rax), %ymm10
    vbroadcastsd (%rcx), %ymm11
    vbroadcastsd (%rdx), %ymm12
    vbroadcastsd (%rsi), %ymm13

    vmulpd  %ymm8,  %ymm10, %ymm14
    vaddpd  %ymm14, %ymm0,  %ymm0
    vmulpd  %ymm8,  %ymm11, %ymm15
    vaddpd  %ymm15, %ymm1,  %ymm1
    vmulpd  %ymm8,  %ymm12, %ymm14
    vaddpd  %ymm14, %ymm2,  %ymm2
    vmulpd  %ymm8,  %ymm13, %ymm15
    vaddpd  %ymm15, %ymm3,  %ymm3

    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    addq    %r14, %r8
    decq    %r10
    jnz     .Lk4

    vbroadcastsd 64(%rsp), %ymm8
    vmulpd  %ymm8, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm3, %ymm3

    vbroadcastsd 72(%rsp), %ymm8
    movq    %r11, %rax
    movq    %rax, %rcx
    addq    24(%rsp), %rcx
    movq    %rax, %rdx
    addq    32(%rsp), %rdx
    movq    %rax, %rsi
    addq    40(%rsp), %rsi

    vmulpd  (%rax), %ymm8,  %ymm9
    vaddpd  %ymm9,  %ymm0,  %ymm0
    vmulpd  (%rcx), %ymm8,  %ymm10
    vaddpd  %ymm10, %ymm1,  %ymm1
    vmulpd  (%rdx), %ymm8,  %ymm11
    vaddpd  %ymm11, %ymm2,  %ymm2
    vmulpd  (%rsi), %ymm8,  %ymm12
    vaddpd  %ymm12, %ymm3,  %ymm3

    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, (%rcx)
    vmovupd %ymm2, (%rdx)
    vmovupd %ymm3, (%rsi)

    addq    $32, %r11
    addq    $32, %r13
    subq    $4,  %rdi

/* ------------------------- 4 rows x 1 col ------------------------ */
.Lj1_check:
    testq   %rdi, %rdi
    jz      .Lj_end

.Lj1_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    movq    %r15, %rax
    movq    %rax, %rcx
    addq    0(%rsp), %rcx
    movq    %rax, %rdx
    addq    8(%rsp), %rdx
    movq    %rax, %rsi
    addq    16(%rsp), %rsi
    movq    %r13, %r8
    movq    %rbp, %r10
    shrq    $3, %r10

.Lk1:
    vmovsd  (%r8), %xmm8
    vmulsd  (%rax), %xmm8,  %xmm14
    vaddsd  %xmm14, %xmm0,  %xmm0
    vmulsd  (%rcx), %xmm8,  %xmm15
    vaddsd  %xmm15, %xmm1,  %xmm1
    vmulsd  (%rdx), %xmm8,  %xmm14
    vaddsd  %xmm14, %xmm2,  %xmm2
    vmulsd  (%rsi), %xmm8,  %xmm15
    vaddsd  %xmm15, %xmm3,  %xmm3

    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    addq    %r14, %r8
    decq    %r10
    jnz     .Lk1

    vmovsd  64(%rsp), %xmm8
    vmulsd  %xmm8, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm1, %xmm1
    vmulsd  %xmm8, %xmm2, %xmm2
    vmulsd  %xmm8, %xmm3, %xmm3

    vmovsd  72(%rsp), %xmm8
    movq    %r11, %rax
    movq    %rax, %rcx
    addq    24(%rsp), %rcx
    movq    %rax, %rdx
    addq    32(%rsp), %rdx
    movq    %rax, %rsi
    addq    40(%rsp), %rsi

    vmulsd  (%rax), %xmm8,  %xmm9
    vaddsd  %xmm9,  %xmm0,  %xmm0
    vmulsd  (%rcx), %xmm8,  %xmm10
    vaddsd  %xmm10, %xmm1,  %xmm1
    vmulsd  (%rdx), %xmm8,  %xmm11
    vaddsd  %xmm11, %xmm2,  %xmm2
    vmulsd  (%rsi), %xmm8,  %xmm12
    vaddsd  %xmm12, %xmm3,  %xmm3

    vmovsd  %xmm0, (%rax)
    vmovsd  %xmm1, (%rcx)
    vmovsd  %xmm2, (%rdx)
    vmovsd  %xmm3, (%rsi)

    addq    $8, %r11
    addq    $8, %r13
    decq    %rdi
    jnz     .Lj1_loop

.Lj_end:
    /* next block of 4 rows */
    movq    48(%rsp), %rax
    subq    $4, %rax
    jle     .Ldone
    movq    %rax, 48(%rsp)

    movq    %r14, %rcx
    shlq    $2, %rcx
    addq    %rcx, %rbx                  /* pC0 += 4*strideC */
    movq    %rbp, %rcx
    shlq    $2, %rcx
    addq    %rcx, %r15                  /* pA0 += 4*strideA */
    jmp     .Li_loop

.Ldone:
    vzeroupper
    addq    $104, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
