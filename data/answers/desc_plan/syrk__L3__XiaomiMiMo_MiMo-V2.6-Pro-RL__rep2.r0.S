# syrk:  C <- beta * C + alpha * (A * A^T),  only the lower triangle of C (j <= i).
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
#
# System V AMD64:  %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta,
#                  %rdx = C, %rcx = A.
#
# C is n x n, A is n x m, both row-major.  Each element of the lower triangle
# is written with a single 8-byte store addressed as C + i*(8*n) + j*8 with
# j <= i, so the strict upper triangle of C is never touched.
#
# The k-accumulation of every dot product is done with several vector
# accumulators, so the summation order over k is not strictly sequential; this
# is the usual BLAS-style behaviour and only affects the last bits.
#
# Register map (see also the loop structure at the bottom):
#   %r15 n            %r14 m            %r13 8*n        %r12 8*m
#   %r11 base of A    %r10 m>>2         %r8  m&3
#   %rbx i            %rbp j            %rdx &C[i][0]   %rax &A[i][0]   %r9 &A[j][0]
#   %ymm2,%ymm3 vector accumulators, %ymm7 two-double tail acc, %xmm10 scalar acc

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              # n
        movq    %rsi, %r14              # m
        testq   %r15, %r15
        jle     .Ldone                  # n <= 0 : nothing valid to touch
        testq   %r14, %r14
        js      .Ldone                  # m < 0  : invalid

        movq    %r15, %r13
        shlq    $3, %r13                # 8*n  : byte stride between rows of C
        movq    %r14, %r12
        shlq    $3, %r12                # 8*m  : byte stride between rows of A
        movq    %rcx, %r11              # base of A
        movq    %r14, %r10
        shrq    $2, %r10                # n4 = m >> 2 : 4-double chunks per row
        movq    %r14, %r8
        andq    $3, %r8                 # tail = m & 3 elements left over

        xorl    %ebx, %ebx              # i = 0
        movq    %r11, %rax              # rax = &A[i][0]

        .p2align 4
.Li_loop:
        movq    %r11, %r9               # r9  = &A[j][0]; j restarts at 0 every i
        xorl    %ebp, %ebp              # j = 0

        .p2align 4
.Lj_loop:
        # ---- dot product of row i and row j of A, length m -------------------
        movq    %rax, %rdi              # walk pointer along row i
        movq    %r9, %rsi               # walk pointer along row j
        movq    %r10, %rcx              # number of 4-double chunks
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm10, %ymm10, %ymm10

        shrq    $1, %rcx                # 8 doubles per loop iteration
        jz      .Lchunk_odd

        .p2align 4
.Lchunk_loop:
        vmovupd (%rdi), %ymm4
        vmovupd 32(%rdi), %ymm5
        vmovupd (%rsi), %ymm6
        vmovupd 32(%rsi), %ymm8
        vmulpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm8, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $64, %rdi
        addq    $64, %rsi
        decq    %rcx
        jnz     .Lchunk_loop

.Lchunk_odd:                            # one remaining 32-byte chunk (n4 odd)
        testb   $1, %r10b
        jz      .Ltail
        vmovupd (%rdi), %ymm4
        vmovupd (%rsi), %ymm6
        vmulpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $32, %rdi
        addq    $32, %rsi

.Ltail:                                 # tail = m & 3 remaining elements
        cmpq    $1, %r8
        je      .Ltail1
        cmpq    $2, %r8
        jb      .Lreduce                # tail == 0
        # tail == 2 or 3 : one 2-double chunk
        vmovupd (%rdi), %xmm4
        vmovupd (%rsi), %xmm6
        vmulpd  %xmm6, %xmm4, %xmm4
        vaddpd  %xmm4, %xmm7, %xmm7
        addq    $16, %rdi
        addq    $16, %rsi
        cmpq    $3, %r8
        jne     .Lreduce
        # tail == 3 : one single double
        vmovsd  (%rdi), %xmm4
        vmovsd  (%rsi), %xmm6
        vmulsd  %xmm6, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm10, %xmm10
        jmp     .Lreduce

.Ltail1:                                # tail == 1 : one single double
        vmovsd  (%rdi), %xmm4
        vmovsd  (%rsi), %xmm6
        vmulsd  %xmm6, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm10, %xmm10

.Lreduce:
        # scalar = sum(ymm2) + sum(ymm3) + sum(xmm7) + xmm10
        vaddpd  %ymm3, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm6
        vaddpd  %xmm6, %xmm2, %xmm2     # 2 lanes: lane0 = a0+a2, lane1 = a1+a3
        vpermilpd $1, %xmm2, %xmm6      # swap the two lanes
        vaddsd  %xmm6, %xmm2, %xmm2     # lane0 = a0+a1+a2+a3
        vaddsd  %xmm2, %xmm10, %xmm10

        vpermilpd $1, %xmm7, %xmm6      # swap the two double-tail lanes
        vaddsd  %xmm6, %xmm7, %xmm6
        vaddsd  %xmm6, %xmm10, %xmm10   # full dot product in xmm10

        # ---- C[i][j] = beta*C[i][j] + alpha*s ------------------------------
        vmulsd  %xmm0, %xmm10, %xmm10   # alpha * s
        vmovsd  (%rdx,%rbp,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4     # beta * C[i][j]
        vaddsd  %xmm4, %xmm10, %xmm10
        vmovsd  %xmm10, (%rdx,%rbp,8)   # single 8-byte store: upper triangle safe

        # ---- next column j ------------------------------------------------
        addq    %r12, %r9               # next row of A for the j index
        incq    %rbp
        cmpq    %rbx, %rbp
        jle     .Lj_loop                # j <= i  (diagonal included)

        # ---- next row i ---------------------------------------------------
        addq    %r13, %rdx              # next row of C
        addq    %r12, %rax              # next row of A
        incq    %rbx
        cmpq    %r15, %rbx
        jl      .Li_loop                # i < n

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
