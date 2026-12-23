/* call-id: 108710 */
# =====================================================================
#  mvt -- matrix-vector + A^T-vector accumulation kernel
#
#      x1[i] += SUM_j A[i*n + j] * y_1[j]
#      x2[i] += SUM_j A[j*n + i] * y_2[j]
#
#  void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
#  GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
#  Uses plain AVX (256-bit) instructions only: no FMA3, no AVX-512.
#  All vector accesses are unaligned-safe; no alignment is assumed.
#
#  Part 1 walks A row by row (unit stride) and computes one dot
#  product per row using two 4-lane AVX accumulators, an optional
#  extra 4-lane block, and a scalar tail (n & 3 elements).
#
#  Part 2 walks A row by row as well: the transposed accumulation
#  x2[i] += A[j][i]*y_2[j] is done as one vector AXPY per row j:
#  for every i, x2[i] += y_2[j] * A[j][i], i.e. the product is
#  (broadcast y_2[j]) * (A row element) and x2 is the ADDEND --
#  x2 must never be a multiplicand.  A stays unit stride.  (No
#  array aliasing is possible per the contract.)
#
#  Argument registers on entry (System V AMD64):
#      %rdi = n      %rsi = x1     %rdx = x2
#      %rcx = y_1    %r8  = y_2    %r9  = A
# =====================================================================

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

# --------------------- part 1: x1 += A*y1 ----------------------------
        xorl    %r12d, %r12d            # i = 0
        movq    %r9,  %r10              # r10 = &A[i][0]  (runs over rows)

.Lp1_row:
        cmpq    %r12, %rdi              # while (i < n)
        jbe     .Lp1_done

        vmovsd  (%rsi,%r12,8), %xmm0    # x1[i]; tail terms collect here

        movq    %r10, %r14              # r14 = &A[i][0]
        movq    %rcx, %r13              # r13 = &y_1[0]
        leaq    (%r10,%rdi,8), %rax     # rax = end of row i (row + n doubles)
        movq    %rdi, %r15
        andq    $-8,  %r15              # n & ~7
        leaq    (%r14,%r15,8), %r15     # r15 = end of the 8-block region
        vxorpd  %ymm1, %ymm1, %ymm1     # accumulator A
        vxorpd  %ymm7, %ymm7, %ymm7     # accumulator B

        .p2align 4
.Lp1_vec8:                              # 8 elements per iteration
        cmpq    %r15, %r14
        jae     .Lp1_maybe4
        vmovupd (%r14), %ymm2           # A[i][j .. j+3]
        vmovupd (%r13), %ymm3           # y1[j .. j+3]
        vmulpd  %ymm3, %ymm2, %ymm2     # A * y1  (product first)
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd 32(%r14), %ymm2         # A[i][j+4 .. j+7]
        vmovupd 32(%r13), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2     # A * y1
        vaddpd  %ymm2, %ymm7, %ymm7
        addq    $64,  %r14
        addq    $64,  %r13
        jmp     .Lp1_vec8

.Lp1_maybe4:                            # one extra 4-lane block if (n & 4)
        leaq    32(%r14), %r15          # r15 reused as temp
        cmpq    %rax, %r15
        ja      .Lp1_tail
        vmovupd (%r14), %ymm2
        vmovupd (%r13), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2     # A * y1
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $32,  %r14
        addq    $32,  %r13

.Lp1_tail:                              # scalar tail: up to 3 elements
        cmpq    %rax, %r14
        jae     .Lp1_hadd
        vmovsd  (%r14), %xmm2
        vmulsd  (%r13), %xmm2, %xmm2    # A[i][j] * y1[j]  (product first)
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8,   %r14
        addq    $8,   %r13
        jmp     .Lp1_tail

.Lp1_hadd:                              # horizontal add + x1[i], store
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1     # {a0+a2, a1+a3}
        vextractf128 $1, %ymm7, %xmm3
        vaddpd  %xmm3, %xmm7, %xmm7     # {b0+b2, b1+b3}
        vaddpd  %xmm7, %xmm1, %xmm1
        vpermilpd $1, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1     # complete dot product
        vaddsd  %xmm0, %xmm1, %xmm1     # + x1[i] (initial value / tail)
        vmovsd  %xmm1, (%rsi,%r12,8)    # x1[i] = result

        incq    %r12
        leaq    (%r10,%rdi,8), %r10     # advance one matrix row (n doubles)
        jmp     .Lp1_row

.Lp1_done:

# --------------------- part 2: x2 += A^T*y2 --------------------------
        leaq    (%rdx,%rdi,8), %rax     # rax = x2 + n*8  (end of x2)
        movq    %rdi, %rcx
        andq    $-8,  %rcx
        leaq    (%rdx,%rcx,8), %r11     # r11 = x2 + (n&~7)*8 (8-block end)
        movq    %r9,  %rbx              # rbx = &A[j][0]
        movq    %r8,  %r13              # r13 = &y_2[j]
        leaq    (%r8,%rdi,8), %r15      # r15 = end of y_2

.Lp2_j:
        cmpq    %r15, %r13              # j < n ?
        jae     .Lp2_done
        vbroadcastsd (%r13), %ymm4      # y_2[j] in every lane
        movq    %rdx, %r10              # r10 = &x2[0]

        .p2align 4
.Lp2_vec8:                              # 8 elements per iteration
        cmpq    %r11, %r10
        jae     .Lp2_maybe4
        vmovupd (%r10), %ymm2
        vmovupd (%rbx), %ymm3           # A[j][i .. i+3]
        vmulpd  %ymm4, %ymm3, %ymm3     # y_2[j] * A[j][i .. i+3]
        vaddpd  %ymm3, %ymm2, %ymm2     # + x2[i .. i+3]
        vmovupd %ymm2, (%r10)
        vmovupd 32(%r10), %ymm2
        vmovupd 32(%rbx), %ymm3         # A[j][i+4 .. i+7]
        vmulpd  %ymm4, %ymm3, %ymm3     # y_2[j] * A[j][i+4 .. i+7]
        vaddpd  %ymm3, %ymm2, %ymm2     # + x2[i+4 .. i+7]
        vmovupd %ymm2, 32(%r10)
        addq    $64,  %r10
        addq    $64,  %rbx
        jmp     .Lp2_vec8

.Lp2_maybe4:                            # one extra 4-lane block if (n & 4)
        leaq    32(%r10), %rcx          # rcx reused as temp
        cmpq    %rax, %rcx
        ja      .Lp2_rem
        vmovupd (%r10), %ymm2
        vmovupd (%rbx), %ymm3
        vmulpd  %ymm4, %ymm3, %ymm3     # y_2[j] * A[j][i .. i+3]
        vaddpd  %ymm3, %ymm2, %ymm2     # + x2[i .. i+3]
        vmovupd %ymm2, (%r10)
        addq    $32,  %r10
        addq    $32,  %rbx

.Lp2_rem:                               # scalar tail: up to 3 elements
        cmpq    %rax, %r10
        jae     .Lp2_nextj
        vmovsd  (%rbx), %xmm2           # A[j][i]
        vmulsd  %xmm4, %xmm2, %xmm2     # * y_2[j]  (product first)
        vaddsd  (%r10), %xmm2, %xmm2    # + x2[i]
        vmovsd  %xmm2, (%r10)
        addq    $8,   %r10
        addq    $8,   %rbx
        jmp     .Lp2_rem

.Lp2_nextj:
        addq    $8,   %r13              # j++  (rbx has advanced exactly n*8)
        jmp     .Lp2_j

.Lp2_done:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
