/* atax(long m, long n, const double *A, const double *x,
 *       double *y, double *tmp)
 *
 * Computes y = A^T (A x), using tmp (length m) as scratch.
 *
 * System V AMD64 arguments:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Uses AVX (4-wide doubles), unaligned accesses, no external calls.
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        movq    %rsi, %rbx
        andq    $-4, %rbx               /* rbx = n rounded down to a multiple of 4 */

        /* ---- Phase 1: tmp[i] = sum_j A[i*n+j] * x[j] ---- */
        xorq    %r10, %r10              /* r10 = i */
.Lp1_i:
        cmpq    %rdi, %r10
        jge     .Lp1_done
        movq    %r10, %rax
        imulq   %rsi, %rax              /* rax = i*n */
        leaq    (%rdx,%rax,8), %rax     /* rax = &A[i*n] (row pointer) */
        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator */
        xorq    %r11, %r11              /* r11 = j */
.Lp1_j4:
        cmpq    %rbx, %r11              /* while j + 4 <= n */
        jge     .Lp1_red
        vmovupd (%rax,%r11,8), %ymm1
        vmulpd  (%rcx,%r11,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %r11
        jmp     .Lp1_j4
.Lp1_red:                               /* horizontal sum of ymm0 into xmm0 */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
.Lp1_j1:                                /* scalar tail */
        cmpq    %rsi, %r11
        jge     .Lp1_store
        vmovsd  (%rax,%r11,8), %xmm1
        vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %r11
        jmp     .Lp1_j1
.Lp1_store:
        vmovsd  %xmm0, (%r9,%r10,8)     /* tmp[i] */
        incq    %r10
        jmp     .Lp1_i
.Lp1_done:

        /* ---- Phase 2: y[j] = sum_i A[i*n+j] * tmp[i] ---- */
        /* zero y */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %r11, %r11
.Lzero4:
        cmpq    %rbx, %r11
        jge     .Lzero1
        vmovupd %ymm0, (%r8,%r11,8)
        addq    $4, %r11
        jmp     .Lzero4
.Lzero1:
        cmpq    %rsi, %r11
        jge     .Lzero_done
        vmovsd  %xmm0, (%r8,%r11,8)
        incq    %r11
        jmp     .Lzero1
.Lzero_done:

        /* accumulate row by row: y[j] += tmp[i] * A[i*n+j] */
        xorq    %r10, %r10              /* r10 = i */
.Lp2_i:
        cmpq    %rdi, %r10
        jge     .Lp2_done
        movq    %r10, %rax
        imulq   %rsi, %rax
        leaq    (%rdx,%rax,8), %rax     /* rax = &A[i*n] */
        vbroadcastsd (%r9,%r10,8), %ymm2/* ymm2 = tmp[i] in all lanes */
        xorq    %r11, %r11              /* r11 = j */
.Lp2_j4:
        cmpq    %rbx, %r11
        jge     .Lp2_j1
        vmovupd (%rax,%r11,8), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  (%r8,%r11,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r8,%r11,8)
        addq    $4, %r11
        jmp     .Lp2_j4
.Lp2_j1:                                /* scalar tail */
        cmpq    %rsi, %r11
        jge     .Lp2_next
        vmovsd  (%rax,%r11,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  (%r8,%r11,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8,%r11,8)
        incq    %r11
        jmp     .Lp2_j1
.Lp2_next:
        incq    %r10
        jmp     .Lp2_i
.Lp2_done:
        vzeroupper
        popq    %rbx
        ret
        .size   atax, .-atax
