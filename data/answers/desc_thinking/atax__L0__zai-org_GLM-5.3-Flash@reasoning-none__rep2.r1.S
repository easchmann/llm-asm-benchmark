/*
 * atax.S  —  y = A^T * (A * x)   (PolyBench-style atax kernel)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * System V AMD64 args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 *
 * Computes:
 *   for j in [0,n): y[j] = 0
 *   for i in [0,m):
 *     tmp[i] = sum_j A[i*n+j] * x[j]
 *     for j in [0,n): y[j] += A[i*n+j] * tmp[i]
 *
 * Callee-saved registers used: rbx, rbp, r12, r13, r14, r15 — ALL of
 * them are saved on entry and restored before returning.
 *
 * Uses AVX/AVX2 (VEX 128/256-bit) encodings only; no AVX-512, no FMA.
 * All vector loads/stores are unaligned-safe.  Sizes are honored at
 * run time; tails handled element by element.  Makes no function calls.
 */
    .text
    .p2align 4
    .globl atax
    .type atax, @function
atax:
    /* Save callee-saved registers used below. */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments into callee-saved registers. */
    movq %rdi, %rbx             /* rbx = m                        */
    movq %rsi, %r12             /* r12 = n                        */
    movq %rcx, %r14             /* r14 = x                        */
    movq %rdx, %rcx             /* rcx = running row pointer (A)  */
    movq %r8,  %rbp             /* rbp = y                        */
    movq %r9,  %r15             /* r15 = running tmp pointer      */

    /* r11 = n & ~7  (elements handled by 8-wide vector blocks)
     * r13 = n %  8  (tail element count)                             */
    movq %r12, %r11
    andq $-8, %r11
    movq %r12, %r13
    andq $7,  %r13

    /* ---------------- y[0 .. n-1] = 0.0 ---------------- */
    vxorps %ymm1, %ymm1, %ymm1
    movq %r12, %rax
    movq %rbp, %rdi
    .p2align 4
.Lzero_loop:
    cmpq $4, %rax
    jb .Lzero_tail
    vmovupd %ymm1, (%rdi)
    addq $32, %rdi
    subq $4, %rax
    jmp .Lzero_loop
.Lzero_tail:
    testq %rax, %rax
    jz .Lzero_done
.Lzero_one:
    vmovsd %xmm1, (%rdi)
    addq $8, %rdi
    decq %rax
    jnz .Lzero_one
.Lzero_done:

    xorl %r10d, %r10d           /* i = 0 */
    .p2align 4
.Li_loop:
    /* -------- tmp[i] = sum_j A[i][j] * x[j] (dot product) -------- */
    vxorps %ymm1, %ymm1, %ymm1  /* accumulator, columns j%8 in [0,4)   */
    vxorps %ymm2, %ymm2, %ymm2  /* accumulator, columns j%8 in [4,8)   */
    movq %rcx, %rdx             /* rdx = A row cursor                  */
    movq %r14, %rsi             /* rsi = x cursor                      */
    movq %r11, %rax
    testq %rax, %rax
    jz .Ldot_reduce
    .p2align 4
.Ldot_vec:
    vmovupd (%rdx), %ymm0
    vmulpd  (%rsi), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd 32(%rdx), %ymm3
    vmulpd  32(%rsi), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq $64, %rdx
    addq $64, %rsi
    subq $8, %rax
    jnz .Ldot_vec
.Ldot_reduce:
    /* horizontal sum of the two 4-way accumulators into xmm1 low */
    vaddpd       %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd       %xmm2, %xmm1, %xmm1
    vunpckhpd    %xmm1, %xmm1, %xmm2
    vaddsd       %xmm2, %xmm1, %xmm1
.Ldot_tail:
    movq %r13, %rax             /* remaining scalars (n % 8) */
    testq %rax, %rax
    jz .Ldot_end
.Ldot_scalar:
    vmovsd (%rdx), %xmm0
    vmulsd (%rsi), %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm1
    addq $8, %rdx
    addq $8, %rsi
    decq %rax
    jnz .Ldot_scalar
.Ldot_end:
    vmovsd %xmm1, (%r15)        /* store tmp[i] */
    vbroadcastsd (%r15), %ymm7  /* ymm7 = tmp[i] in all lanes */

    /* -------- y[j] += tmp[i] * A[i][j]   (scaled row update) -------- */
    movq %rcx, %rsi             /* rsi = A row cursor */
    movq %rbp, %rdi             /* rdi = y cursor     */
    movq %r11, %rax
    testq %rax, %rax
    jz .Ly_tail
    .p2align 4
.Ly_vec:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vaddpd  (%rdi), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    vmovupd 32(%rsi), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vaddpd  32(%rdi), %ymm0, %ymm0
    vmovupd %ymm0, 32(%rdi)
    addq $64, %rsi
    addq $64, %rdi
    subq $8, %rax
    jnz .Ly_vec
.Ly_tail:
    movq %r13, %rax
    testq %rax, %rax
    jz .Ly_end
.Ly_scalar:
    vmovsd (%rsi), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vaddsd (%rdi), %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rax
    jnz .Ly_scalar
.Ly_end:
    leaq (%rcx,%r12,8), %rcx    /* advance row pointer by n doubles */
    addq $8, %r15               /* advance tmp pointer              */
    incq %r10                   /* i++                              */
    cmpq %rbx, %r10
    jb .Li_loop

    vzeroupper                  /* clear AVX state before returning  */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
