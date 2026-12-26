# mm2.S -- x86-64 AT&T assembly (SysV AMD64 ABI)
#
#   tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
#   D[i][j]   = beta  * D[i][j] + sum_k tmp[i][k]*C[k][j]
#
# Args (SysV):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D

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

        movq    %rdi, %r15              # ni
        movq    %rsi, %r14              # nj
        movq    %rdx, %r13              # nk  (stage 1) -> later i (stage 2)
        movq    %rcx, %r12              # nl

        subq    $32, %rsp
        # comment: saved regs at -8..-40(%rbp); scratch (-72, -64) below them

        movq    16(%rbp), %rbx          # rbx = B
        movq    24(%rbp), %rax
        movq    %rax, -72(%rbp)         # C
        movq    32(%rbp), %rax
        movq    %rax, -64(%rbp)         # D

        vbroadcastsd %xmm0, %ymm15      # alpha
        vbroadcastsd %xmm1, %ymm14      # beta

        # ====================== STAGE 1 ======================
        xorq    %r11, %r11              # i = 0

.L1_i:
        cmpq    %r15, %r11
        jge     .L2_start

        movq    %r11, %rax
        imulq   %r13, %rax
        leaq    (%r9,%rax,8), %rsi      # &A[i][0]

        movq    %r11, %rax
        imulq   %r14, %rax
        leaq    (%r8,%rax,8), %rdi      # &tmp[i][0]

        xorq    %rcx, %rcx

.L1_j4:
        leaq    4(%rcx), %rax
        cmpq    %r14, %rax
        jg      .L1_j1

        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rdx, %rdx

.L1_k4:
        cmpq    %r13, %rdx
        jge     .L1_k4_end

        vmovsd  (%rsi,%rdx,8), %xmm1
        vbroadcastsd %xmm1, %ymm1

        movq    %rdx, %rax
        imulq   %r14, %rax
        addq    %rcx, %rax
        vmovupd (%rbx,%rax,8), %ymm2

        vmulpd  %ymm2, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        incq    %rdx
        jmp     .L1_k4

.L1_k4_end:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rcx,8)
        addq    $4, %rcx
        jmp     .L1_j4

.L1_j1:
        cmpq    %r14, %rcx
        jge     .L1_i_end

        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rdx, %rdx

.L1_k1:
        cmpq    %r13, %rdx
        jge     .L1_k1_end

        vmovsd  (%rsi,%rdx,8), %xmm1
        movq    %rdx, %rax
        imulq   %r14, %rax
        addq    %rcx, %rax
        vmulsd  (%rbx,%rax,8), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rdx
        jmp     .L1_k1

.L1_k1_end:
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rcx,8)
        incq    %rcx
        jmp     .L1_j1

.L1_i_end:
        incq    %r11
        jmp     .L1_i

        # ====================== STAGE 2 ======================
.L2_start:
        movq    -72(%rbp), %r10         # r10 = C
        movq    -64(%rbp), %r11         # r11 = D

        xorq    %r13, %r13              # reuse r13 as i (nk not needed anymore)

.L2_i:
        cmpq    %r15, %r13
        jge     .L2_end

        movq    %r13, %rax
        imulq   %r14, %rax
        leaq    (%r8,%rax,8), %rsi      # &tmp[i][0]

        movq    %r13, %rax
        imulq   %r12, %rax
        leaq    (%r11,%rax,8), %rdi     # &D[i][0]

        xorq    %rcx, %rcx

.L2_j4:
        leaq    4(%rcx), %rax
        cmpq    %r12, %rax
        jg      .L2_j1

        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rdx, %rdx

.L2_k4:
        cmpq    %r14, %rdx
        jge     .L2_k4_end

        vmovsd  (%rsi,%rdx,8), %xmm1
        vbroadcastsd %xmm1, %ymm1

        movq    %rdx, %rax
        imulq   %r12, %rax
        addq    %rcx, %rax
        vmovupd (%r10,%rax,8), %ymm2

        vmulpd  %ymm2, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        incq    %rdx
        jmp     .L2_k4

.L2_k4_end:
        vmovupd (%rdi,%rcx,8), %ymm2
        vmulpd  %ymm14, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rcx,8)
        addq    $4, %rcx
        jmp     .L2_j4

.L2_j1:
        cmpq    %r12, %rcx
        jge     .L2_i_end

        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rdx, %rdx

.L2_k1:
        cmpq    %r14, %rdx
        jge     .L2_k1_end

        vmovsd  (%rsi,%rdx,8), %xmm1
        movq    %rdx, %rax
        imulq   %r12, %rax
        addq    %rcx, %rax
        vmulsd  (%r10,%rax,8), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rdx
        jmp     .L2_k1

.L2_k1_end:
        vmovsd  (%rdi,%rcx,8), %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm2
        vmovsd  %xmm2, (%rdi,%rcx,8)
        incq    %rcx
        jmp     .L2_j1

.L2_i_end:
        incq    %r13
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
