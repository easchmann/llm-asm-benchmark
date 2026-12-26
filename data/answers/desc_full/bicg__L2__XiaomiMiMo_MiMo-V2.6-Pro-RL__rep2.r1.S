#
#   void bicg(long m, long n, const double *A, double *s, double *q,
#             const double *p, const double *r);
#
#   s[j] = sum_i A[i][j] * r[i]      (j = 0 .. m-1)   s = A^T * r
#   q[i] = sum_j A[i][j] * p[j]      (i = 0 .. n-1)   q = A   * p
#
# A is n x m row-major: A[i*m + j].
#
# Single pass over the rows of A.  For each row i:
#     q[i] = row_i . p          (vectorised dot product into 4 ymm accumulators)
#     s   += row_i * r[i]       (vectorised AXPY into s)
# s is zeroed first (it is output-only, its incoming contents are meaningless).
#
# Registers (all caller-saved; the function makes no calls):
#   r10 = m (constant)          rax = rows left (n)
#   rdx = A cursor (advances m*8 bytes per row)
#   rcx = s base                rdi = s cursor (reset each row)
#   r9  = p base                rsi = p cursor (reset each row)
#   r8  = q cursor (advances 8 bytes per row)
#   r11 = r cursor (advances 8 bytes per row)
#   rbp = elements left in the current row (callee-saved, pushed)
#

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r11           # 7th argument: r
        pushq   %rbp                    # scratch register

        movq    %rdi, %r10              # r10 = m
        movq    %rsi, %rax              # rax = n

        # ---- zero s[0..m-1] : s is output only and we accumulate ----
        movq    %rcx, %rdi              # s cursor
        movq    %r10, %rbp              # m elements
        vxorpd  %ymm0, %ymm0, %ymm0
        cmpq    $4, %rbp
        jb      .Lztail
        .p2align 4
.Lzvec:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rbp
        cmpq    $4, %rbp
        jae     .Lzvec
.Lztail:
        testq   %rbp, %rbp
        jz      .Lzdone
.Lzscal:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rbp
        jnz     .Lzscal
.Lzdone:

        testq   %rax, %rax
        je      .Lend

        .p2align 5
.Lrow:
        movq    %r9,  %rsi              # p cursor for this row
        movq    %rcx, %rdi              # s cursor for this row
        vbroadcastsd (%r11), %ymm7      # ymm7 = [r[i] r[i] r[i] r[i]]

        vxorpd  %ymm12, %ymm12, %ymm12 # 4 dot-product accumulators
        vxorpd  %ymm13, %ymm13, %ymm13
        vxorpd  %ymm14, %ymm14, %ymm14
        vxorpd  %ymm15, %ymm15, %ymm15
        vxorpd  %ymm5,  %ymm5,  %ymm5   # scalar-tail accumulator

        movq    %r10, %rbp              # elements left in the row
        cmpq    $16, %rbp
        jb      .Ltest4

        .p2align 4
.Lvec16:
        vmovupd  0(%rdx),  %ymm0        # 16 elements of A[i][*]
        vmovupd  32(%rdx), %ymm1
        vmovupd  64(%rdx), %ymm2
        vmovupd  96(%rdx), %ymm3

        # ---- s[j] += A[i][j] * r[i] -------------------------------
        vmulpd   %ymm7, %ymm0, %ymm4
        vmulpd   %ymm7, %ymm1, %ymm8
        vmulpd   %ymm7, %ymm2, %ymm9
        vmulpd   %ymm7, %ymm3, %ymm10

        vaddpd   0(%rdi),  %ymm4,  %ymm4
        vaddpd   32(%rdi), %ymm8,  %ymm8
        vaddpd   64(%rdi), %ymm9,  %ymm9
        vaddpd   96(%rdi), %ymm10, %ymm10

        vmovupd  %ymm4,   0(%rdi)
        vmovupd  %ymm8,  32(%rdi)
        vmovupd  %ymm9,  64(%rdi)
        vmovupd  %ymm10, 96(%rdi)

        # ---- dot-product: A[i][j] * p[j] --------------------------
        vmovupd  0(%rsi),  %ymm4
        vmovupd  32(%rsi), %ymm8
        vmovupd  64(%rsi), %ymm9
        vmovupd  96(%rsi), %ymm10

        vmulpd   %ymm0, %ymm4,  %ymm4
        vmulpd   %ymm1, %ymm8,  %ymm8
        vmulpd   %ymm2, %ymm9,  %ymm9
        vmulpd   %ymm3, %ymm10, %ymm10

        vaddpd   %ymm4,  %ymm12, %ymm12
        vaddpd   %ymm8,  %ymm13, %ymm13
        vaddpd   %ymm9,  %ymm14, %ymm14
        vaddpd   %ymm10, %ymm15, %ymm15

        addq    $128, %rdx
        addq    $128, %rsi
        addq    $128, %rdi
        subq    $16, %rbp
        cmpq    $16, %rbp
        jae     .Lvec16

        .p2align 4
.Ltest4:
        cmpq    $4, %rbp
        jb      .Lscal

        .p2align 4
.Lvec4:
        vmovupd  (%rdx), %ymm0
        vmulpd   %ymm7, %ymm0, %ymm4
        vaddpd   (%rdi), %ymm4, %ymm4
        vmovupd  %ymm4, (%rdi)          # s[j..j+3] update
        vmovupd  (%rsi), %ymm4
        vmulpd   %ymm0, %ymm4, %ymm4
        vaddpd   %ymm4, %ymm12, %ymm12  # dot accumulate
        addq    $32, %rdx
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rbp
        cmpq    $4, %rbp
        jae     .Lvec4

        .p2align 4
.Lscal:
        testq   %rbp, %rbp
        jz      .Lreduce
.Lsloop:
        vmovsd   (%rdx), %xmm0           # A[i][j]
        vmovsd   (%rsi), %xmm2           # p[j]
        vmulsd   %xmm7, %xmm0, %xmm4     # A[i][j] * r[i]
        vaddsd   (%rdi), %xmm4, %xmm4
        vmovsd   %xmm4, (%rdi)           # s[j] += ...
        vmulsd   %xmm0, %xmm2, %xmm4     # A[i][j] * p[j]
        vaddsd   %xmm4, %xmm5, %xmm5
        addq    $8, %rdx
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rbp
        jnz     .Lsloop

        # ---- horizontal sum of the dot product, store q[i] --------
.Lreduce:
        vaddpd   %ymm13, %ymm12, %ymm12   # ymm12 = [a0+a2, a1+a3, a4+a6, a5+a7]
        vaddpd   %ymm15, %ymm14, %ymm14
        vaddpd   %ymm14, %ymm12, %ymm12   # all 8 partials merged pairwise
        vextractf128 $1, %ymm12, %xmm13   # high 4 -> xmm13
        vaddpd   %xmm13, %xmm12, %xmm12   # [lo0+hi0, lo1+hi1]
        vpermilpd $1, %xmm12, %xmm13      # swap the two doubles
        vaddsd   %xmm13, %xmm12, %xmm12   # full horizontal sum
        vaddsd   %xmm5,  %xmm12, %xmm12   # plus scalar tail
        vmovsd   %xmm12, (%r8)            # q[i]

        addq    $8, %r11                # next row of r
        addq    $8, %r8                 # next element of q
        decq    %rax
        jnz     .Lrow

.Lend:
        vzeroupper
        popq    %rbp
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
