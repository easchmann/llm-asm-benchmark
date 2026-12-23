/* atax: y = A^T * (A * x)
 *
 *   void atax(long m, long n, const double *A, const double *x,
 *             double *y, double *tmp)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * A is m x n, row-major.  x,y have n elements, tmp has m elements.
 *
 * Strategy (single pass over A, fused):
 *   y[0..n-1] = 0
 *   for i in 0..m-1:
 *       s = dot(A[i][*], x)        ; tmp[i] = s
 *       y[*] += s * A[i][*]
 *
 * SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        testq   %rdi, %rdi              /* m <= 0 ? */
        jle     .Lret
        testq   %rsi, %rsi              /* n <= 0 ? */
        jle     .Lret

        movq    %rsi, %r10
        andq    $-4, %r10               /* r10 = n & ~3  */
        movq    %rsi, %r12
        andq    $-8, %r12               /* r12 = n & ~7  */
        movq    %rsi, %r13
        shlq    $3, %r13                /* r13 = n * 8 (row stride in bytes) */

        movq    %rdx, %rbx              /* rbx = current row pointer */
        xorq    %r14, %r14              /* r14 = i */

/* ---------------- zero y[0..n-1] ---------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rax, %rax
        .p2align 4
.Lzero4:
        cmpq    %r10, %rax
        jge     .Lzero1
        vmovupd %ymm0, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lzero4
        .p2align 4
.Lzero1:
        cmpq    %rsi, %rax
        jge     .Lzero_done
        movq    $0, (%r8,%rax,8)
        incq    %rax
        jmp     .Lzero1
.Lzero_done:

/* ---------------- main loop over rows ---------------- */
        .p2align 4
.Lrow:
        /* ---- dot product: s = sum_j row[j]*x[j] ---- */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        xorq    %rax, %rax

        .p2align 4
.Ldot8:
        cmpq    %r12, %rax
        jge     .Ldot8_end
        vmovupd (%rbx,%rax,8), %ymm3
        vmovupd 32(%rbx,%rax,8), %ymm4
        vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
        vmulpd  32(%rcx,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $8, %rax
        jmp     .Ldot8
        .p2align 4
.Ldot8_end:
        vaddpd  %ymm2, %ymm1, %ymm1

        /* at most one more 4-wide block */
        cmpq    %r10, %rax
        jge     .Ldot4_end
        vmovupd (%rbx,%rax,8), %ymm3
        vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $4, %rax
.Ldot4_end:
        /* horizontal sum of ymm1 into xmm1[0] */
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1

        .p2align 4
.Ldot1:
        cmpq    %rsi, %rax
        jge     .Ldot_done
        vmovsd  (%rbx,%rax,8), %xmm3
        vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        incq    %rax
        jmp     .Ldot1
.Ldot_done:

        /* tmp[i] = s */
        vmovsd  %xmm1, (%r9,%r14,8)

        /* ---- y[*] += s * row[*] ---- */
        vbroadcastsd %xmm1, %ymm0
        xorq    %rax, %rax

        .p2align 4
.Laxpy8:
        cmpq    %r12, %rax
        jge     .Laxpy8_end
        vmovupd (%rbx,%rax,8), %ymm3
        vmovupd 32(%rbx,%rax,8), %ymm4
        vmulpd  %ymm0, %ymm3, %ymm3
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  (%r8,%rax,8), %ymm3, %ymm3
        vaddpd  32(%r8,%rax,8), %ymm4, %ymm4
        vmovupd %ymm3, (%r8,%rax,8)
        vmovupd %ymm4, 32(%r8,%rax,8)
        addq    $8, %rax
        jmp     .Laxpy8
        .p2align 4
.Laxpy8_end:
        cmpq    %r10, %rax
        jge     .Laxpy4_end
        vmovupd (%rbx,%rax,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vaddpd  (%r8,%rax,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rax,8)
        addq    $4, %rax
.Laxpy4_end:
        .p2align 4
.Laxpy1:
        cmpq    %rsi, %rax
        jge     .Laxpy_done
        vmovsd  (%rbx,%rax,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%r8,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rax,8)
        incq    %rax
        jmp     .Laxpy1
.Laxpy_done:

        addq    %r13, %rbx              /* next row */
        incq    %r14
        cmpq    %rdi, %r14
        jl      .Lrow

.Lret:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
