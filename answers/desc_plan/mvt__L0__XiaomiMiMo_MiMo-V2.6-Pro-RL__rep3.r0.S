# mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j]*y_1[j]
# x2[i] += sum_j A[j*n+i]*y_2[j]
#
# A is n x n, row-major.
# System V AMD64 ABI: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # save arguments into callee-saved registers
        movq    %rdi, %rbx              # n
        movq    %r9,  %rbp              # A
        movq    %rsi, %r12              # x1
        movq    %rdx, %r13              # x2
        movq    %rcx, %r14              # y_1
        movq    %r8,  %r15              # y_2

        movq    %rbx, %r10
        shlq    $3,   %r10              # r10 = 8*n  (row stride in bytes)

        ####################################################################
        # Phase 1:  x1[i] += sum_j A[i*n+j] * y_1[j]
        # walk rows of A contiguously; stream y_1 contiguously
        ####################################################################
        movq    %rbx, %rdi              # outer counter
        movq    %r12, %rsi              # &x1[0]
        movq    %rbp, %rax              # &A[0]  -> &A[i*n]

.Lp1_row:
        vxorpd  %ymm0, %ymm0, %ymm0     # 4-lane accumulator
        vxorpd  %xmm5, %xmm5, %xmm5     # tail accumulator (2 lanes)

        movq    %rbx, %rcx              # j remaining
        movq    %r14, %r8               # &y_1[0]
        movq    %rax, %r9               # &A[i*n+0]

        cmpq    $4, %rcx
        jb      .Lp1_tail

.Lp1_vec:
        vmovupd (%r9), %ymm1            # A[i*n+j .. j+3]
        vmovupd (%r8), %ymm2            # y_1[j .. j+3]
        vmulpd  %ymm2, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $32, %r9
        addq    $32, %r8
        subq    $4,  %rcx
        cmpq    $4,  %rcx
        jae     .Lp1_vec

.Lp1_tail:
        cmpq    $2, %rcx
        jb      .Lp1_tail1

        vmovupd (%r9), %xmm1            # two leftover elements
        vmovupd (%r8), %xmm2
        vmulpd  %xmm2, %xmm1, %xmm3
        vaddpd  %xmm3, %xmm5, %xmm5
        addq    $16, %r9
        addq    $16, %r8
        subq    $2,  %rcx

.Lp1_tail1:
        testq   %rcx, %rcx
        jz      .Lp1_reduce

        vmovsd  (%r9), %xmm1
        vmovsd  (%r8), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm5, %xmm5

.Lp1_reduce:
        # horizontal reduction of ymm0 (4 lanes)
        vextractf128 $1, %ymm0, %xmm6   # xmm6 = high half
        vaddpd  %xmm0, %xmm6, %xmm6     # 2 lanes  (high + low)
        vunpckhpd %xmm6, %xmm6, %xmm7   # xmm7[0] = xmm6[1]
        vaddsd  %xmm6, %xmm7, %xmm6     # xmm6[0] = sum of 4 lanes

        # horizontal reduction of xmm5 (2 lanes)
        vunpckhpd %xmm5, %xmm5, %xmm7
        vaddsd  %xmm5, %xmm7, %xmm5     # xmm5[0] = sum of 2 tail lanes

        vaddsd  %xmm5, %xmm6, %xmm6     # total

        vmovsd  (%rsi), %xmm3
        vaddsd  %xmm6, %xmm3, %xmm3
        vmovsd  %xmm3, (%rsi)

        addq    $8,  %rsi
        addq    %r10, %rax
        decq    %rdi
        jnz     .Lp1_row

        ####################################################################
        # Phase 2:  x2[i] += sum_j A[j*n+i] * y_2[j]
        # process 4 columns at a time: load 4 contiguous A entries of a row,
        # broadcast y_2[j] and accumulate into 4 lanes.
        ####################################################################
        movq    %rbx, %rdi
        shrq    $2,   %rdi              # number of 4-column blocks
        movq    %r13, %rsi              # &x2[0]
        movq    %rbp, %rax              # &A[0] -> &A[i0]

        testq   %rdi, %rdi
        jz      .Lp2_tail

.Lp2_block:
        vxorpd  %ymm0, %ymm0, %ymm0     # 4 column accumulators
        movq    %rbx, %rcx              # j counter
        movq    %r15, %r8               # &y_2[0]
        movq    %rax, %r9               # &A[0*n + i0] -> &A[j*n + i0]

.Lp2_inner:
        vmovupd (%r9), %ymm1            # A[j*n+i0 .. i0+3]
        vbroadcastsd (%r8), %ymm2       # y_2[j] in all 4 lanes
        vmulpd  %ymm2, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    %r10, %r9
        addq    $8,   %r8
        decq    %rcx
        jnz     .Lp2_inner

        vmovupd (%rsi), %ymm3
        vaddpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%rsi)

        addq    $32, %rsi
        addq    $32, %rax
        decq    %rdi
        jnz     .Lp2_block

.Lp2_tail:
        movq    %rbx, %rcx
        andq    $3,   %rcx              # number of leftover columns (0..3)
        cmpq    $2, %rcx
        jb      .Lp2_one_col

        # ----- two leftover columns -----
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rbx, %rdi              # j counter
        movq    %r15, %r8               # &y_2[0]
        movq    %rax, %r9

.Lp2_inner2:
        vmovupd (%r9), %xmm1            # A[j*n+i0], A[j*n+i0+1]
        vmovddup (%r8), %xmm2           # y_2[j] in both lanes
        vmulpd  %xmm2, %xmm1, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm0
        addq    %r10, %r9
        addq    $8,   %r8
        decq    %rdi
        jnz     .Lp2_inner2

        vmovupd (%rsi), %xmm3
        vaddpd  %xmm0, %xmm3, %xmm3
        vmovupd %xmm3, (%rsi)

        addq    $16, %rsi
        addq    $16, %rax
        subq    $2,  %rcx

.Lp2_one_col:
        testq   %rcx, %rcx
        jz      .Ldone

        # ----- one leftover column -----
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rbx, %rdi
        movq    %r15, %r8
        movq    %rax, %r9

.Lp2_inner1:
        vmovsd  (%r9), %xmm1
        vmovsd  (%r8), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    %r10, %r9
        addq    $8,   %r8
        decq    %rdi
        jnz     .Lp2_inner1

        vmovsd  (%rsi), %xmm3
        vaddsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%rsi)

.Ldone:
        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mvt, .-mvt

        .section        .note.GNU-stack,"",@progbits
