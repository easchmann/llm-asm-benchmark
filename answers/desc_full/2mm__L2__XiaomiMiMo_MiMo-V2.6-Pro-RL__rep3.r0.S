#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
#   A   : ni x nk      B : nk x nj      C : nj x nl
#   tmp : ni x nj (scratch)             D : ni x nl  (input / output)
#
#   D = alpha * A * B * C + beta * D
#
#   Pass 1:  tmp = alpha * (A*B)                        (tmp is ni x nj)
#   Pass 2:  D   = beta * D + tmp * C
#
#   GNU assembler, AT&T syntax, System V AMD64 ABI.  No external calls.
#
        .section .note.GNU-stack,"",@progbits

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function

mm2:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp

        movsd   %xmm0, (%rsp)           # alpha
        movsd   %xmm1, 8(%rsp)          # beta

        # incoming:  rdi=ni rsi=nj rdx=nk rcx=nl r8=tmp r9=A
        # stack args at [rsp+88]=B, [rsp+96]=C, [rsp+104]=D
        movq    %rdi, %r12              # r12 = ni
        movq    %rsi, %r13              # r13 = nj
        movq    %rdx, %r14              # r14 = nk
        movq    %rcx, %r15              # r15 = nl
        movq    %r9,  %rdi              # rdi = running A   row pointer
        movq    %r8,  %rsi              # rsi = running tmp row pointer
        movq    88(%rsp), %rbx          # rbx = B
        # r8 keeps the tmp base for pass 2

        # =================================================================
        #  Pass 1 :  tmp = alpha * (A * B)      (ni x nk) * (nk x nj)
        #  inner loop accumulates 12 columns of tmp (3 AVX accumulators)
        # =================================================================
        leaq    -12(%r13), %r10         # r10 = nj - 12   (12-wide blocks)
        leaq    -4(%r13),  %r9          # r9  = nj - 4    (4-wide blocks)
        xorq    %rbp, %rbp              # i = 0

.L1_i:
        leaq    (%rdi,%r14,8), %r11     # r11 = &A[i][nk]
        xorq    %rcx, %rcx              # j = 0

        .p2align 4
.L1_12:
        cmpq    %r10, %rcx              # j > nj-12 ?
        jg      .L1_4
        leaq    (%rbx,%rcx,8), %rdx     # pB = &B[0][j]
        movq    %rdi, %rax              # pA = &A[i][0]
        vxorpd  %ymm0, %ymm0, %ymm0     # acc0
        vxorpd  %ymm1, %ymm1, %ymm1     # acc1
        vxorpd  %ymm2, %ymm2, %ymm2     # acc2
.L1_12k:
        vbroadcastsd (%rax), %ymm3              # A[i][k]
        vmulpd  (%rdx),   %ymm3, %ymm4          # * B[k][j  ..j+3 ]
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  32(%rdx), %ymm3, %ymm4          # * B[k][j+4..j+7 ]
        vaddpd  %ymm4, %ymm1, %ymm1
        vmulpd  64(%rdx), %ymm3, %ymm4          # * B[k][j+8..j+11]
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $8, %rax
        leaq    (%rdx,%r13,8), %rdx             # pB += nj
        cmpq    %r11, %rax
        jb      .L1_12k

        vbroadcastsd (%rsp), %ymm3              # alpha
        vmulpd  %ymm3, %ymm0, %ymm0
        vmulpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm0, (%rsi,%rcx,8)            # tmp[i][j  ..j+3 ]
        vmovupd %ymm1, 32(%rsi,%rcx,8)          # tmp[i][j+4..j+7 ]
        vmovupd %ymm2, 64(%rsi,%rcx,8)          # tmp[i][j+8..j+11]
        addq    $12, %rcx
        jmp     .L1_12

        .p2align 4
.L1_4:
        cmpq    %r9, %rcx               # j > nj-4 ?
        jg      .L1_1
        leaq    (%rbx,%rcx,8), %rdx
        movq    %rdi, %rax
        vxorpd  %ymm0, %ymm0, %ymm0
.L1_4k:
        vbroadcastsd (%rax), %ymm3
        vmulpd  (%rdx), %ymm3, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $8, %rax
        leaq    (%rdx,%r13,8), %rdx
        cmpq    %r11, %rax
        jb      .L1_4k
        vbroadcastsd (%rsp), %ymm3              # alpha
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%rcx,8)
        addq    $4, %rcx
        jmp     .L1_4

        .p2align 4
.L1_1:
        cmpq    %r13, %rcx
        jge     .L1_inext
        leaq    (%rbx,%rcx,8), %rdx
        movq    %rdi, %rax
        xorpd   %xmm5, %xmm5                    # s = 0
.L1_1k:
        movsd   (%rax), %xmm4
        mulsd   (%rdx), %xmm4
        addsd   %xmm4, %xmm5
        addq    $8, %rax
        leaq    (%rdx,%r13,8), %rdx
        cmpq    %r11, %rax
        jb      .L1_1k
        mulsd   (%rsp), %xmm5                   # * alpha
        movsd   %xmm5, (%rsi,%rcx,8)
        incq    %rcx
        jmp     .L1_1

.L1_inext:
        leaq    (%rdi,%r14,8), %rdi             # A   row += nk
        leaq    (%rsi,%r13,8), %rsi             # tmp row += nj
        incq    %rbp
        cmpq    %r12, %rbp
        jl      .L1_i

        # =================================================================
        #  Pass 2 :  D = beta*D + tmp * C         (ni x nj) * (nj x nl)
        #  inner loop accumulates 12 columns of D (3 AVX accumulators)
        # =================================================================
        movq    %r8,  %rsi              # rsi = &tmp[0][0]  (running row pointer)
        movq    104(%rsp), %r9          # r9  = &D[0][0]    (running row pointer)
        movq    96(%rsp),  %rbp         # rbp = C
        movq    %r15, %r10
        subq    $12, %r10               # r10 = nl - 12
        leaq    -4(%r15), %r14          # r14 = nl - 4
        xorq    %r8, %r8                # i = 0

        .p2align 4
.L2_i:
        leaq    (%rsi,%r13,8), %r11     # r11 = &tmp[i][nj]
        xorq    %rcx, %rcx              # l = 0

        .p2align 4
.L2_12:
        cmpq    %r10, %rcx              # l > nl-12 ?
        jg      .L2_4
        leaq    (%r9,%rcx,8), %rbx      # pD = &D[i][l]
        vbroadcastsd 8(%rsp), %ymm3     # beta
        vmovupd (%rbx),    %ymm0        # beta * D[i][l ..l+3 ]
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%rbx),  %ymm1        # beta * D[i][l+4..l+7 ]
        vmulpd  %ymm3, %ymm1, %ymm1
        vmovupd 64(%rbx),  %ymm2        # beta * D[i][l+8..l+11]
        vmulpd  %ymm3, %ymm2, %ymm2
        leaq    (%rbp,%rcx,8), %rdx     # pC = &C[0][l]
        movq    %rsi, %rax              # pT = &tmp[i][0]
.L2_12j:
        vbroadcastsd (%rax), %ymm3              # tmp[i][j]
        vmulpd  (%rdx),   %ymm3, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  32(%rdx), %ymm3, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmulpd  64(%rdx), %ymm3, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $8, %rax
        leaq    (%rdx,%r15,8), %rdx             # pC += nl
        cmpq    %r11, %rax
        jb      .L2_12j
        vmovupd %ymm0, (%rbx)
        vmovupd %ymm1, 32(%rbx)
        vmovupd %ymm2, 64(%rbx)
        addq    $12, %rcx
        jmp     .L2_12

        .p2align 4
.L2_4:
        cmpq    %r14, %rcx              # l > nl-4 ?
        jg      .L2_1
        leaq    (%r9,%rcx,8), %rbx
        vbroadcastsd 8(%rsp), %ymm3     # beta
        vmovupd (%rbx), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        leaq    (%rbp,%rcx,8), %rdx
        movq    %rsi, %rax
.L2_4j:
        vbroadcastsd (%rax), %ymm3
        vmulpd  (%rdx), %ymm3, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $8, %rax
        leaq    (%rdx,%r15,8), %rdx
        cmpq    %r11, %rax
        jb      .L2_4j
        vmovupd %ymm0, (%rbx)
        addq    $4, %rcx
        jmp     .L2_4

        .p2align 4
.L2_1:
        cmpq    %r15, %rcx
        jge     .L2_inext
        leaq    (%r9,%rcx,8), %rbx
        movsd   (%rbx), %xmm5
        mulsd   8(%rsp), %xmm5                  # beta * D[i][l]
        leaq    (%rbp,%rcx,8), %rdx
        movq    %rsi, %rax
.L2_1j:
        movsd   (%rax), %xmm4
        mulsd   (%rdx), %xmm4
        addsd   %xmm4, %xmm5
        addq    $8, %rax
        leaq    (%rdx,%r15,8), %rdx
        cmpq    %r11, %rax
        jb      .L2_1j
        movsd   %xmm5, (%rbx)
        incq    %rcx
        jmp     .L2_1

.L2_inext:
        leaq    (%rsi,%r13,8), %rsi             # tmp row += nj
        leaq    (%r9,%r15,8),  %r9              # D   row += nl
        incq    %r8
        cmpq    %r12, %r8
        jl      .L2_i

        vzeroupper
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
