#
# bicg(m, n, A, s, q, p, r)
#
#   void bicg(long m, long n, const double *A,
#             double *s, double *q,
#             const double *p, const double *r);
#
# A is n x m, row major: A[i*m + j].
#   s[j] = sum_i A[i][j] * r[i]   (j = 0 .. m-1)      s = A^T * r
#   q[i] = sum_j A[i][j] * p[j]   (i = 0 .. n-1)      q = A   * p
#
# Algorithm: single pass over the rows of A.  For each row i
#   q[i] = row_i . p      (vectorized dot product)
#   s   += row_i * r[i]   (vectorized AXPY into s)
#
# Register usage (all caller-saved, no calls are made):
#   r10 = m (constant)          rax = rows left (n)
#   rdx = pointer into A  (advances exactly m*8 bytes per row)
#   rsi = pointer into p  (reset per row)      r9  = p base
#   rdi = pointer into s  (reset per row)      rcx = s base
#   r8  = pointer into q  (advances 8 bytes per row)
#   r11 = pointer into r  (advances 8 bytes per row)
#   rbp = elements left in the current row
#

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r11           # 7th argument: r
        pushq   %rbp                    # row counter (callee saved)

        movq    %rdi, %r10              # r10 = m
        movq    %rsi, %rax              # rax = n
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

        movq    %r10, %rbp              # elements left
        cmpq    $16, %rbp
        jb      .Ltest4

        .p2align 4
.Lvec16:
        vmovupd  0(%rdx),  %ymm0        # 16 elements of A[i][*]
        vmovupd  32(%rdx), %ymm1
        vmovupd  64(%rdx), %ymm2
        vmovupd  96(%rdx), %ymm3

        # ---- s[j] += A[i][j] * r[i] ---------------------------------
        vmulpd   %ymm7, %ymm0, %ymm4
        vmulpd   %ymm7, %ymm1, %ymm8
        vmulpd   %ymm7, %ymm2, %ymm9
        vmulpd   %ymm7, %ymm3, %ymm10

        vaddpd   0(%rdi),  %ymm4,  %ymm4
        vaddpd   32(%rdi), %ymm8,  %ymm8
        vaddpd   64(%rdi), %ymm9,  %ymm9
        vaddpd   96(%rdi), %ymm10, %ymm10

        vmovupd  %ymm4,  0(%rdi)
        vmovupd  %ymm8,  32(%rdi)
        vmovupd  %ymm9,  64(%rdi)
        vmovupd  %ymm10, 96(%rdi)

        # ---- q[i] += A[i][j] * p[j] --------------------------------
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

        addq     $128, %rdx
        addq     $128, %rsi
        addq     $128, %rdi
        subq     $16, %rbp
        cmpq     $16, %rbp
        jae      .Lvec16

        .p2align 4
.Ltest4:
        cmpq     $4, %rbp
        jb       .Lscal

        .p2align 4
.Lvec4:
        vmovupd  (%rdx), %ymm0
        vmulpd   %ymm7, %ymm0, %ymm4
        vaddpd   (%rdi), %ymm4, %ymm4
        vmovupd  %ymm4, (%rdi)          # s[j..j+3] update
        vmovupd  (%rsi), %ymm4
        vmulpd   %ymm0, %ymm4, %ymm4
        vaddpd   %ymm4, %ymm12, %ymm12  # dot accumulate
        addq     $32, %rdx
        addq     $32, %rsi
        addq     $32, %rdi
        subq     $4, %rbp
        cmpq     $4, %rbp
        jae      .Lvec4

        .p2align 4
.Lscal:
        testq    %rbp, %rbp
        jz       .Lreduce
.Lsloop:
        vmovsd   (%rdx), %xmm0           # A[i][j]
        vmovsd   (%rsi), %xmm2           # p[j]
        vmulsd   %xmm7, %xmm0, %xmm4     # A[i][j] * r[i]
        vaddsd   (%rdi), %xmm4, %xmm4
        vmovsd   %xmm4, (%rdi)           # s[j] += ...
        vmulsd   %xmm0, %xmm2, %xmm4     # A[i][j] * p[j]
        vaddsd   %xmm4, %xmm5, %xmm5
        addq     $8, %rdx
        addq     $8, %rsi
        addq     $8, %rdi
        decq     %rbp
        jnz      .Lsloop

        # ---- horizontal sum of the dot product, store q[i] ----------
.Lreduce:
        vaddpd   %ymm13, %ymm12, %ymm12
        vaddpd   %ymm15, %ymm14, %ymm14
        vaddpd   %ymm14, %ymm12, %ymm12
        vhaddpd  %ymm12, %ymm12, %ymm12
        vextractf128 $1, %ymm12, %xmm13
        vaddsd   %xmm13, %xmm12, %xmm12
        vaddsd   %xmm5,  %xmm12, %xmm12  # plus scalar tail
        vmovsd   %xmm12, (%r8)

        addq     $8, %r11                # next row of r
        addq     $8, %r8                 # next element of q
        decq     %rax
        jnz      .Lrow

.Lend:
        vzeroupper
        popq    %rbp
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
