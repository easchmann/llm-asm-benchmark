/*
 *  atax  -  y = A^T * (A * x)
 *
 *  void atax(long m, long n, const double *A, const double *x,
 *            double *y, double *tmp);
 *
 *    A   : m x n matrix, row major, element (i,j) = A[i*n + j]
 *    x   : n doubles
 *    y   : n doubles (output only, overwritten with zeros on entry)
 *    tmp : m doubles  (tmp[i] = dot(A row i, x))
 *
 *  System V AMD64 ABI:  rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 *  Register map used in the body:
 *    rdi = rows still to do         rsi = 8*n (row stride, bytes)
 *    rdx = pointer to current row of A
 *    rbx = x (fixed)                r8  = y (fixed)
 *    r9  = pointer to current tmp[i]
 *    r12 = (8*n) & ~31   bytes covered by whole ymm chunks
 *    r13 = ((8*n) & 31) / 8   number of trailing scalars  (0..3)
 *    rax, r10, r11 = scratch
 *
 *  Only SSE2 / AVX (and AVX2-compatible encodings) are used: no FMA,
 *  no AVX-512, no function calls.  The multi-accumulator vectorisation
 *  evaluates the same sums in a different, but mathematically identical,
 *  order (= a few ulp) compared to a strictly sequential evaluation.
 */

        .text
        .globl  atax
        .type   atax,@function
        .p2align 5
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        movq    %rcx, %rbx              # rbx = x  (constant)

        salq    $3, %rsi                # rsi = 8*n = bytes per row
        movq    %rsi, %r12
        andq    $-32, %r12              # r12 = whole 32-byte chunks of a row
        movq    %rsi, %r13
        andq    $31, %r13
        shrq    $3, %r13                # r13 = trailing doubles (0..3)

        # ---------------------------------------------------------------
        #  y[0..n) = 0
        # ---------------------------------------------------------------
        vpxor   %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax              # byte offset
.Lzero_vec:
        cmpq    %r12, %rax
        jae     .Lzero_tail
        vmovupd %ymm0, (%r8,%rax)
        addq    $32, %rax
        jmp     .Lzero_vec

.Lzero_tail:
        movq    %r13, %rcx
        testq   %rcx, %rcx
        jz      .Lrows_test
.Lzero_tail_loop:
        vmovsd  %xmm0, (%r8,%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .Lzero_tail_loop

.Lrows_test:
        testq   %rdi, %rdi
        jz      .Ldone

        # ===============================================================
        #  for i = 0 .. m-1
        # ===============================================================
        .p2align 4
.Lrow:
        # ---------------------------------------------------------------
        #  tmp[i] = sum_j A[i*n+j] * x[j]
        # ---------------------------------------------------------------
        vpxor   %ymm2, %ymm2, %ymm2     # accumulate 4 vectors
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm4, %ymm4, %ymm4
        vpxor   %ymm5, %ymm5, %ymm5
        vpxor   %xmm7, %xmm7, %xmm7     # scalar tail accumulator
        xorl    %eax, %eax              # byte offset within the row

        leaq    -128(%r12), %r10        # offset limit for 4-block unroll
        cmpq    %r10, %rax
        jg      .Ldot_rem               # row shorter than 128 bytes

        .p2align 4
.Ldot_big:
        vmovupd (%rdx,%rax), %ymm0
        vmulpd  (%rbx,%rax), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2

        vmovupd 32(%rdx,%rax), %ymm0
        vmulpd  32(%rbx,%rax), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm3, %ymm3

        vmovupd 64(%rdx,%rax), %ymm0
        vmulpd  64(%rbx,%rax), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4

        vmovupd 96(%rdx,%rax), %ymm0
        vmulpd  96(%rbx,%rax), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm5, %ymm5

        addq    $128, %rax
        cmpq    %r10, %rax
        jle     .Ldot_big

.Ldot_rem:
        leaq    32(%rax), %r11
        cmpq    %r12, %r11
        ja      .Ldot_tail
        vmovupd (%rdx,%rax), %ymm0
        vmulpd  (%rbx,%rax), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        movq    %r11, %rax
        jmp     .Ldot_rem

.Ldot_tail:
        movq    %r13, %r11
        testq   %r11, %r11
        jz      .Ldot_hsum
.Ldot_tail_loop:
        vmovsd  (%rdx,%rax), %xmm0
        vmulsd  (%rbx,%rax), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm7, %xmm7
        addq    $8, %rax
        decq    %r11
        jnz     .Ldot_tail_loop

        # horizontal reduction of the vector accumulators
.Ldot_hsum:
        vaddpd   %ymm3, %ymm2, %ymm2
        vaddpd   %ymm5, %ymm4, %ymm4
        vaddpd   %ymm4, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm0
        vaddpd   %xmm2, %xmm0, %xmm0
        vmovhlps %xmm0, %xmm0, %xmm1
        vaddsd   %xmm1, %xmm0, %xmm0
        vaddsd   %xmm7, %xmm0, %xmm0    # + scalar tail
        vmovsd   %xmm0, (%r9)           # tmp[i] = ...

        # ---------------------------------------------------------------
        #  y[0..n) += A[i*n+j] * tmp[i]
        # ---------------------------------------------------------------
        vbroadcastsd (%r9), %ymm6       # ymm6 = tmp[i]
        xorl    %eax, %eax

        leaq    -128(%r12), %r10
        cmpq    %r10, %rax
        jg      .Lay_rem

        .p2align 4
.Lay_big:
        vmovupd (%r8,%rax), %ymm0
        vmulpd  (%rdx,%rax), %ymm6, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r8,%rax)

        vmovupd 32(%r8,%rax), %ymm0
        vmulpd  32(%rdx,%rax), %ymm6, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, 32(%r8,%rax)

        vmovupd 64(%r8,%rax), %ymm0
        vmulpd  64(%rdx,%rax), %ymm6, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, 64(%r8,%rax)

        vmovupd 96(%r8,%rax), %ymm0
        vmulpd  96(%rdx,%rax), %ymm6, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, 96(%r8,%rax)

        addq    $128, %rax
        cmpq    %r10, %rax
        jle     .Lay_big

.Lay_rem:
        leaq    32(%rax), %r11
        cmpq    %r12, %r11
        ja      .Lay_tail
        vmovupd (%r8,%rax), %ymm0
        vmulpd  (%rdx,%rax), %ymm6, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r8,%rax)
        movq    %r11, %rax
        jmp     .Lay_rem

.Lay_tail:
        movq    %r13, %r11
        testq   %r11, %r11
        jz      .Lrow_next
.Lay_tail_loop:
        vmovsd  (%r8,%rax), %xmm0
        vmulsd  (%rdx,%rax), %xmm6, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%rax)
        addq    $8, %rax
        decq    %r11
        jnz     .Lay_tail_loop

        # ---------------------------------------------------------------
        #  next i
        # ---------------------------------------------------------------
.Lrow_next:
        addq    %rsi, %rdx              # A row pointer += 8*n
        addq    $8, %r9                 # tmp pointer += 1
        decq    %rdi
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax

        .section        .note.GNU-stack,"",@progbits
