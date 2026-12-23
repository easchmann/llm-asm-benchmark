# mm2.S  --  x86-64 AT&T assembly for
#   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
#   D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
#
# System V AMD64 ABI:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8  = tmp, r9 = A
#   stack(16) = B, stack(24) = C, stack(32) = D  (rbp-relative)

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        subq    $32, %rsp          # local scratch for B, C, D bases

        # Sizes (callee-saved)
        movq    %rdi, %r15         # r15 = ni
        movq    %rsi, %r14         # r14 = nj
        movq    %rdx, %r13         # r13 = nk
        movq    %rcx, %r12         # r12 = nl

        # Array bases
        # r8 = tmp, r9 = A (already); pull B, C, D from caller's stack
        movq    16(%rbp), %rax
        movq    %rax, -8(%rbp)     # -8  -> B
        movq    24(%rbp), %rax
        movq    %rax, -16(%rbp)    # -16 -> C
        movq    32(%rbp), %rax
        movq    %rax, -24(%rbp)    # -24 -> D

        # Broadcast scalars into ymm
        vbroadcastsd %xmm0, %ymm15 # ymm15 = alpha
        vbroadcastsd %xmm1, %ymm14 # ymm14 = beta

        # =================================================================
        # STAGE 1:  tmp = alpha * (A * B)     -- B is nk x nj, row-major
        #   tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
        # Inner k-loop processes 4 j's at a time (A[i][k] broadcast).
        # =================================================================
        xorq    %rbx, %rbx        # i = 0

.L1_i:
        cmpq    %r15, %rbx
        jge     .L2_start

        # r10 = &A[i][0]
        movq    %rbx, %rax
        imulq   %r13, %rax        # i*nk
        leaq    (%r9,%rax,8), %r10

        # r11 = &tmp[i][0]
        movq    %rbx, %rax
        imulq   %r14, %rax        # i*nj
        leaq    (%r8,%rax,8), %r11

        movq    -8(%rbp), %rdi    # rdi = B base

        xorq    %rcx, %rcx        # j = 0

.L1_j4:
        leaq    4(%rcx), %rax
        cmpq    %r14, %rax
        jg      .L1_j1            # fewer than 4 j's remain

        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rdx, %rdx        # k = 0

.L1_k4:
        cmpq    %r13, %rdx
        jge     .L1_k4_end

        # ymm1 = A[i][k] broadcast
        vmovsd  (%r10,%rdx,8), %xmm1
        vbroadcastsd %xmm1, %ymm1

        # ymm2 = B[k][j..j+3]
        movq    %rdx, %rax
        imulq   %r14, %rax        # k*nj
        addq    %rcx, %rax        # + j
        vmovupd (%rdi,%rax,8), %ymm2

        vmulpd  %ymm2, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        incq    %rdx
        jmp     .L1_k4

.L1_k4_end:
        vmulpd  %ymm15, %ymm0, %ymm0        # * alpha
        vmovupd %ymm0, (%r11,%rcx,8)        # store tmp[i][j..j+3]

        addq    $4, %rcx
        jmp     .L1_j4

        # scalar tail: j from rcx to nj-1
.L1_j1:
        cmpq    %r14, %rcx
        jge     .L1_i_end

        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rdx, %rdx

.L1_k1:
        cmpq    %r13, %rdx
        jge     .L1_k1_end

        vmovsd  (%r10,%rdx,8), %xmm1
        movq    %rdx, %rax
        imulq   %r14, %rax
        addq    %rcx, %rax
        vmulsd  (%rdi,%rax,8), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        incq    %rdx
        jmp     .L1_k1

.L1_k1_end:
        vmulsd  %xmm15, %xmm0, %xmm0        # * alpha
        vmovsd  %xmm0, (%r11,%rcx,8)

        incq    %rcx
        jmp     .L1_j1

.L1_i_end:
        incq    %rbx
        jmp     .L1_i

        # =================================================================
        # STAGE 2:  D = beta * D + tmp * C   -- C is nj x nl, row-major
        #   D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
        # =================================================================
.L2_start:
        movq    -24(%rbp), %rdi   # rdi = D base
        movq    -16(%rbp), %rsi   # rsi = C base

        xorq    %rbx, %rbx        # i = 0

.L2_i:
        cmpq    %r15, %rbx
        jge     .L2_end

        # r10 = &tmp[i][0]
        movq    %rbx, %rax
        imulq   %r14, %rax
        leaq    (%r8,%rax,8), %r10

        # r11 = &D[i][0]
        movq    %rbx, %rax
        imulq   %r12, %rax
        leaq    (%rdi,%rax,8), %r11

        xorq    %rcx, %rcx        # j = 0

.L2_j4:
        leaq    4(%rcx), %rax
        cmpq    %r12, %rax
        jg      .L2_j1

        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rdx, %rdx

.L2_k4:
        cmpq    %r14, %rdx
        jge     .L2_k4_end

        # ymm1 = tmp[i][k] broadcast
        vmovsd  (%r10,%rdx,8), %xmm1
        vbroadcastsd %xmm1, %ymm1

        # ymm2 = C[k][j..j+3]
        movq    %rdx, %rax
        imulq   %r12, %rax        # k*nl
        addq    %rcx, %rax
        vmovupd (%rsi,%rax,8), %ymm2

        vmulpd  %ymm2, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        incq    %rdx
        jmp     .L2_k4

.L2_k4_end:
        # D[i][j..j+3] = beta * D + acc
        vmovupd (%r11,%rcx,8), %ymm2
        vmulpd  %ymm14, %ymm2, %ymm2        # * beta
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rcx,8)

        addq    $4, %rcx
        jmp     .L2_j4

        # scalar tail
.L2_j1:
        cmpq    %r12, %rcx
        jge     .L2_i_end

        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rdx, %rdx

.L2_k1:
        cmpq    %r14, %rdx
        jge     .L2_k1_end

        vmovsd  (%r10,%rdx,8), %xmm1
        movq    %rdx, %rax
        imulq   %r12, %rax
        addq    %rcx, %rax
        vmulsd  (%rsi,%rax,8), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        incq    %rdx
        jmp     .L2_k1

.L2_k1_end:
        # D[i][j] = beta*D[i][j] + acc
        vmovsd  (%r11,%rcx,8), %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm2
        vmovsd  %xmm2, (%r11,%rcx,8)

        incq    %rcx
        jmp     .L2_j1

.L2_i_end:
        incq    %rbx
        jmp     .L2_i

.L2_end:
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

        .section .note.GNU-stack,"",@progbits
