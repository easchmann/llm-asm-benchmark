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

        # Preserve the dimensions and the original tmp base.
        movq    %rdi, %r12              # ni
        movq    %rsi, %r13              # nj
        movq    %rdx, %r14              # nk
        movq    %rcx, %r15              # nl
        movq    %r8, %rbx               # tmp base

        # ymm14/xmm14 hold alpha, ymm15/xmm15 hold beta.
        vbroadcastsd %xmm0, %ymm14
        vbroadcastsd %xmm1, %ymm15
        vxorpd  %ymm3, %ymm3, %ymm3

        # First phase: tmp = alpha * A * B.
        movq    16(%rbp), %r10          # B base
        movq    %r13, %r11
        andq    $-4, %r11               # nj rounded down to a multiple of 4
        movq    %r12, %r8               # remaining rows
        movq    %rbx, %rax              # current tmp row
                                        # r9 is the current A row

.Lmm2_tmp_row:
        # Clear the current tmp row.
        xorl    %ecx, %ecx
.Lmm2_clear_vector:
        cmpq    %r11, %rcx
        jae     .Lmm2_clear_scalar
        vmovupd %ymm3, (%rax,%rcx,8)
        addq    $4, %rcx
        jmp     .Lmm2_clear_vector

.Lmm2_clear_scalar:
        cmpq    %r13, %rcx
        jae     .Lmm2_clear_done
        vmovsd  %xmm3, (%rax,%rcx,8)
        incq    %rcx
        jmp     .Lmm2_clear_scalar

.Lmm2_clear_done:
        movq    %r9, %rdi               # current A element
        movq    %r14, %rdx              # k countdown
        movq    %r10, %rsi              # current B row

.Lmm2_k_loop:
        vbroadcastsd (%rdi), %ymm0
        xorl    %ecx, %ecx

.Lmm2_k_vector:
        cmpq    %r11, %rcx
        jae     .Lmm2_k_scalar
        vmovupd (%rsi,%rcx,8), %ymm1
        vmovupd (%rax,%rcx,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm2
        vmovupd %ymm2, (%rax,%rcx,8)
        addq    $4, %rcx
        jmp     .Lmm2_k_vector

.Lmm2_k_scalar:
        cmpq    %r13, %rcx
        jae     .Lmm2_k_done
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%rax,%rcx,8), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm2
        vmovsd  %xmm2, (%rax,%rcx,8)
        incq    %rcx
        jmp     .Lmm2_k_scalar

.Lmm2_k_done:
        addq    $8, %rdi
        leaq    (%rsi,%r13,8), %rsi      # next B row
        decq    %rdx
        jnz     .Lmm2_k_loop

        movq    %rdi, %r9               # next A row

        # Scale the completed tmp row by alpha.
        xorl    %ecx, %ecx
.Lmm2_alpha_vector:
        cmpq    %r11, %rcx
        jae     .Lmm2_alpha_scalar
        vmovupd (%rax,%rcx,8), %ymm1
        vmulpd  %ymm14, %ymm1, %ymm1
        vmovupd %ymm1, (%rax,%rcx,8)
        addq    $4, %rcx
        jmp     .Lmm2_alpha_vector

.Lmm2_alpha_scalar:
        cmpq    %r13, %rcx
        jae     .Lmm2_alpha_done
        vmovsd  (%rax,%rcx,8), %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1
        vmovsd  %xmm1, (%rax,%rcx,8)
        incq    %rcx
        jmp     .Lmm2_alpha_scalar

.Lmm2_alpha_done:
        leaq    (%rax,%r13,8), %rax      # next tmp row
        decq    %r8
        jnz     .Lmm2_tmp_row

        # Second phase: D = beta * D + tmp * C.
        movq    24(%rbp), %r11           # C base
        movq    32(%rbp), %rdi           # current D row
        movq    %r15, %r10
        andq    $-4, %r10                # nl rounded down to a multiple of 4
        movq    %rbx, %r9                # current tmp element
        movq    %r12, %r8                # remaining rows

.Lmm2_d_row:
        # Scale this D row exactly once.
        xorl    %ecx, %ecx
.Lmm2_beta_vector:
        cmpq    %r10, %rcx
        jae     .Lmm2_beta_scalar
        vmovupd (%rdi,%rcx,8), %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rcx,8)
        addq    $4, %rcx
        jmp     .Lmm2_beta_vector

.Lmm2_beta_scalar:
        cmpq    %r15, %rcx
        jae     .Lmm2_beta_done
        vmovsd  (%rdi,%rcx,8), %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rcx,8)
        incq    %rcx
        jmp     .Lmm2_beta_scalar

.Lmm2_beta_done:
        movq    %r13, %rdx               # j countdown
        movq    %r11, %rsi               # current C row

.Lmm2_j_loop:
        vbroadcastsd (%r9), %ymm0
        xorl    %ecx, %ecx

.Lmm2_j_vector:
        cmpq    %r10, %rcx
        jae     .Lmm2_j_scalar
        vmovupd (%rsi,%rcx,8), %ymm1
        vmovupd (%rdi,%rcx,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm2
        vmovupd %ymm2, (%rdi,%rcx,8)
        addq    $4, %rcx
        jmp     .Lmm2_j_vector

.Lmm2_j_scalar:
        cmpq    %r15, %rcx
        jae     .Lmm2_j_done
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%rdi,%rcx,8), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm2
        vmovsd  %xmm2, (%rdi,%rcx,8)
        incq    %rcx
        jmp     .Lmm2_j_scalar

.Lmm2_j_done:
        addq    $8, %r9                  # next tmp element
        leaq    (%rsi,%r15,8), %rsi      # next C row
        decq    %rdx
        jnz     .Lmm2_j_loop

        leaq    (%rdi,%r15,8), %rdi      # next D row
        decq    %r8
        jnz     .Lmm2_d_row

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
