        .text
        .globl  atax
        .type   atax, @function

/*
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * System V AMD64 arguments:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Register usage inside the routine:
 *   rdi = remaining row counter (m)
 *   rdx = pointer to the current row of A   (advanced by 8*n each row)
 *   rcx = x base pointer
 *   r8  = y base pointer
 *   r9  = pointer to the current tmp[i]     (advanced by 8 each row)
 *   r11 = 8*n  (bytes per row of A, bytes of x and of y)
 *   r10 = byte offset inside the current row
 *   rax = loop counter / remaining byte count
 *   ymm0, ymm1, xmm5 = dot-product accumulators
 *   ymm4 = broadcast of tmp[i]
 *
 * Only caller-saved registers are used, so there is no stack frame and no
 * callee-saved register to preserve.  All memory accesses are unaligned.
 * No AVX-512, no FMA (so the rounding of each multiply/add is the usual one).
 */

        .p2align 4
atax:
        testq   %rdi, %rdi              # m == 0 -> nothing to do
        jz      .Ldone
        testq   %rsi, %rsi              # n == 0 -> nothing to do
        jz      .Ldone

        leaq    (,%rsi,8), %r11         # r11 = 8*n

        /* ---------------- y[0..n-1] = 0 ---------------- */
        movq    %r8, %rax
        movq    %rsi, %r10
        vxorpd  %ymm6, %ymm6, %ymm6
.Lz4:
        cmpq    $4, %r10
        jb      .Lz_tail
        vmovupd %ymm6, (%rax)           # 4 doubles at a time
        addq    $32, %rax
        subq    $4, %r10
        jmp     .Lz4
.Lz_tail:
        cmpq    $2, %r10
        jb      .Lz1
        vmovupd %xmm6, (%rax)           # 2 doubles
        addq    $16, %rax
        subq    $2, %r10
.Lz1:
        testq   %r10, %r10
        jz      .Lrow
        movq    $0, (%rax)              # last double

        .p2align 5
        /* ---------------- for each row i ---------------- */
.Lrow:
        /* ---- tmp[i] = sum_j A[i][j] * x[j] ---- */
        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator lanes 0..3
        vxorpd  %ymm1, %ymm1, %ymm1     # accumulator lanes 4..7
        vxorpd  %xmm5, %xmm5, %xmm5     # accumulator for 16/8 byte tails
        xorl    %r10d, %r10d
        movq    %r11, %rax
        sarq    $6, %rax                # number of 64-byte blocks = n/8
        testq   %rax, %rax
        jz      .Ldot_tail

        .p2align 5
.Ldot:                                  # 8 doubles per iteration
        vmovupd (%rcx,%r10), %ymm3
        vmulpd  (%rdx,%r10), %ymm3, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%rcx,%r10), %ymm3
        vmulpd  32(%rdx,%r10), %ymm3, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $64, %r10
        decq    %rax
        jnz     .Ldot

.Ldot_tail:
        movq    %r11, %rax
        subq    %r10, %rax              # remaining bytes
        cmpq    $32, %rax
        jb      .Ldot16
        vmovupd (%rcx,%r10), %ymm3
        vmulpd  (%rdx,%r10), %ymm3, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %r10
        subq    $32, %rax
.Ldot16:
        cmpq    $16, %rax
        jb      .Ldot8
        vmovupd (%rcx,%r10), %xmm3
        vmulpd  (%rdx,%r10), %xmm3, %xmm2
        vaddpd  %xmm2, %xmm5, %xmm5
        addq    $16, %r10
        subq    $16, %rax
.Ldot8:
        testq   %rax, %rax
        jz      .Ldot_sum
        vmovsd  (%rcx,%r10), %xmm3
        vmulsd  (%rdx,%r10), %xmm3, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5

.Ldot_sum:                              # horizontal reduction of 10 slots
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm0, %ymm0     # ymm5 upper lanes are 0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vshufpd $1, %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)            # tmp[i]

        /* ---- y[j] += A[i][j] * tmp[i]  for j = 0..n-1 ---- */
        vbroadcastsd (%r9), %ymm4
        xorl    %r10d, %r10d
        movq    %r11, %rax
        sarq    $6, %rax
        testq   %rax, %rax
        jz      .Lax_tail

        .p2align 5
.Lax:                                   # 8 doubles per iteration
        vmulpd  (%rdx,%r10), %ymm4, %ymm0
        vaddpd  (%r8,%r10), %ymm0, %ymm0
        vmovupd %ymm0, (%r8,%r10)
        vmulpd  32(%rdx,%r10), %ymm4, %ymm1
        vaddpd  32(%r8,%r10), %ymm1, %ymm1
        vmovupd %ymm1, 32(%r8,%r10)
        addq    $64, %r10
        decq    %rax
        jnz     .Lax

.Lax_tail:
        movq    %r11, %rax
        subq    %r10, %rax
        cmpq    $32, %rax
        jb      .Lax16
        vmulpd  (%rdx,%r10), %ymm4, %ymm0
        vaddpd  (%r8,%r10), %ymm0, %ymm0
        vmovupd %ymm0, (%r8,%r10)
        addq    $32, %r10
        subq    $32, %rax
.Lax16:
        cmpq    $16, %rax
        jb      .Lax8
        vmulpd  (%rdx,%r10), %xmm4, %xmm0
        vaddpd  (%r8,%r10), %xmm0, %xmm0
        vmovupd %xmm0, (%r8,%r10)
        addq    $16, %r10
        subq    $16, %rax
.Lax8:
        testq   %rax, %rax
        jz      .Lrow_next
        vmulsd  (%rdx,%r10), %xmm4, %xmm0
        vaddsd  (%r8,%r10), %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%r10)

.Lrow_next:
        addq    %r11, %rdx              # next row of A
        addq    $8, %r9                 # next tmp[i]
        decq    %rdi
        jnz     .Lrow

        vzeroupper
.Ldone:
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
