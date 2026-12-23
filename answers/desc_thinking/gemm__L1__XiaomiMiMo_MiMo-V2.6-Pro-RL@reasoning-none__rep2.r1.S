        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        # System V Calling Convention:
        #   rdi = ni, rsi = nj, rdx = nk
        #   xmm0 = alpha, xmm1 = beta
        #   rcx = C, r8 = A, r9 = B

        # Spill caller-saved arguments to stack
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        vmovsd  %xmm0, 0(%rsp)         # Save alpha
        vmovsd  %xmm1, 8(%rsp)         # Save beta
        movq    %rcx, 16(%rsp)         # Save C
        movq    %r8, 24(%rsp)          # Save A
        movq    %r9, 32(%rsp)          # Save B
        movq    %rdi, 40(%rsp)         # Save ni
        movq    %rsi, 48(%rsp)         # Save nj
        movq    %rdx, 56(%rsp)         # Save nk

        xor     %r12, %r12             # i = 0
.L_i_loop:
        cmpq    40(%rsp), %r12
        jge     .L_end

        # r15 = &C[i][0] = C + i * nj * 8
        movq    %r12, %rax
        imulq   48(%rsp), %rax
        shlq    $3, %rax
        addq    16(%rsp), %rax
        movq    %rax, %r15

        # ---- Scale C[i][j] *= beta ----
        vbroadcastsd 8(%rsp), %ymm0

        movq    48(%rsp), %rcx         # rcx = nj
        movq    %r15, %rdi
        xor     %rdx, %rdx             # j = 0

        cmpq    $4, %rcx
        jl      .L_scale_scalar

.L_scale_vec:
        vmovupd (%rdi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi)
        addq    $32, %rdi
        addq    $4, %rdx
        movq    %rcx, %rbx
        subq    %rdx, %rbx
        cmpq    $4, %rbx
        jge     .L_scale_vec

.L_scale_scalar:
        cmpq    %rcx, %rdx
        jge     .L_scaling_done

        movsd   8(%rsp), %xmm2
.L_scale_rem:
        movsd   (%rdi), %xmm1
        mulsd   %xmm2, %xmm1
        movsd   %xmm1, (%rdi)
        addq    $8, %rdi
        inc     %rdx
        cmpq    %rcx, %rdx
        jl      .L_scale_rem

.L_scaling_done:
        # ---- C[i][j] += alpha * A[i][k] * B[k][j] for each k ----
        movq    24(%rsp), %r14         # A base
        movq    %r12, %rax
        imulq   56(%rsp), %rax         # i * nk
        shlq    $3, %rax
        addq    %rax, %r14             # r14 = &A[i][0]

        movq    56(%rsp), %r10         # r10 = nk
        movq    32(%rsp), %r11         # r11 = &B[0][0]
        movq    48(%rsp), %r13         # r13 = nj

.L_k_loop:
        testq   %r10, %r10
        jle     .L_next_i

        # scale = alpha * A[i][k]
        movsd   (%r14), %xmm1
        mulsd   0(%rsp), %xmm1          # alpha * A[i][k]
        vbroadcastsd %xmm1, %ymm3

        movq    %r15, %rdi
        movq    %r11, %rbx
        movq    %r13, %rcx
        xor     %rdx, %rdx

        cmpq    $4, %rcx
        jl      .L_inner_scalar

.L_inner_vec:
        vmovupd (%rdi), %ymm0
        vmovupd (%rbx), %ymm2
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        addq    $32, %rbx
        addq    $4, %rdx
        movq    %rcx, %rbp
        subq    %rdx, %rbp
        cmpq    $4, %rbp
        jge     .L_inner_vec

.L_inner_scalar:
        cmpq    %rcx, %rdx
        jge     .L_inner_done

.L_inner_rem:
        movsd   (%rdi), %xmm0
        movsd   (%rbx), %xmm2
        mulsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm0
        movsd   %xmm0, (%rdi)
        addq    $8, %rdi
        addq    $8, %rbx
        inc     %rdx
        cmpq    %rcx, %rdx
        jl      .L_inner_rem

.L_inner_done:
        addq    $8, %r14               # A pointer advances
        movq    %r13, %rax
        shlq    $3, %rax
        addq    %rax, %r11             # B pointer advances
        dec     %r10
        jmp     .L_k_loop

.L_next_i:
        inc     %r12
        jmp     .L_i_loop

.L_end:
        vxorpd  %ymm0, %ymm0, %ymm0
        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
