.section .text
.globl mm3
.type mm3, @function
.p2align 4
mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save register parameters to callee-saved registers
    movq %rdi, %r12        # ni
    movq %rsi, %r13        # nj
    movq %rdx, %r14        # nk
    movq %rcx, %r15        # nl
    movq %r8,  %rbx        # nm
    movq %r9,  %rbp        # E

    # Load stack arguments (A, B, F, C, D, G) into registers
    # Offsets are relative to %rsp after the 6 pushes above.
    movq 56(%rsp), %rax    # A
    movq 64(%rsp), %rcx    # B
    movq 72(%rsp), %rdx    # F
    movq 80(%rsp), %rsi    # C
    movq 88(%rsp), %rdi    # D
    movq 96(%rsp), %r8     # G

    # Allocate space for 6 pointers (A, B, F, C, D, G)
    subq $48, %rsp

    # Store pointers to stack frame
    movq %rax, 0(%rsp)
    movq %rcx, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rsi, 24(%rsp)
    movq %rdi, 32(%rsp)
    movq %r8,  40(%rsp)

    # Compute strides (in bytes)
    leaq (%r14,%r14,8), %r9     # stride_A = nk * 8
    leaq (%r13,%r13,8), %r10    # stride_B = nj * 8
    leaq (%r15,%r15,8), %r11    # stride_F = nl * 8

    # Zero vector for initialization
    vxorps %ymm10, %ymm10, %ymm10

    # ========== First multiplication: E = A * B ==========
    # ni = %r12, nj = %r13, nk = %r14
    # A_base = 0(%rsp), B_base = 8(%rsp), E_base = %rbp
    # stride_A = %r9, stride_B = %r10 (also stride_E)
    movq 0(%rsp), %rax          # row_A = A_base
    movq %rbp, %r11             # row_E = E_base
    movq %r13, %r8
    shrq $2, %r8                # nj_vec = nj / 4

    xorq %rdx, %rdx             # i = 0
.L_loop_i_1:
    # Zero row_E
    xorq %rdi, %rdi
.L_zero_vec_loop_1:
    vmovupd %ymm10, (%r11,%rdi,8)
    addq $4, %rdi
    cmpq %r8, %rdi
    jb .L_zero_vec_loop_1
    movq %r8, %rdi
    shlq $2, %rdi
.L_zero_rem_loop_1:
    cmpq %r13, %rdi
    jae .L_zero_done_1
    vmovsd %xmm10, (%r11,%rdi,8)
    incq %rdi
    jmp .L_zero_rem_loop_1
.L_zero_done_1:

    # Reset row_B to B_base
    movq 8(%rsp), %rcx

    xorq %rsi, %rsi             # k = 0
.L_loop_k_1:
    vmovsd (%rax,%rsi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq %rdi, %rdi
.L_loop_j_vec_1:
    vmovupd (%rcx,%rdi,8), %ymm1
    vmovupd (%r11,%rdi,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rdi,8)
    addq $4, %rdi
    cmpq %r8, %rdi
    jb .L_loop_j_vec_1

    movq %r8, %rdi
    shlq $2, %rdi
.L_loop_j_rem_1:
    cmpq %r13, %rdi
    jae .L_rem_done_1
    vmovsd (%rcx,%rdi,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r11,%rdi,8), %xmm1, %xmm2
    vmovsd %xmm2, (%r11,%rdi,8)
    incq %rdi
    jmp .L_loop_j_rem_1
.L_rem_done_1:

    addq %r10, %rcx             # row_B += stride_B
    incq %rsi
    cmpq %r14, %rsi
    jb .L_loop_k_1

    addq %r9, %rax              # row_A += stride_A
    addq %r10, %r11             # row_E += stride_E
    incq %rdx
    cmpq %r12, %rdx
    jb .L_loop_i_1

    # ========== Second multiplication: F = C * D ==========
    # nj = %r13, nm = %rbx, nl = %r15
    # C_base = 24(%rsp), D_base = 32(%rsp), F_base = 16(%rsp)
    # stride_C = %r9, stride_D = %r11, stride_F = %r11
    movq 24(%rsp), %rax         # row_C = C_base
    movq 16(%rsp), %r10         # row_F = F_base
    leaq (%rbx,%rbx,8), %r9     # stride_C = nm * 8
    movq %r15, %r8
    shrq $2, %r8                # nl_vec = nl / 4

    xorq %rdx, %rdx             # i = 0
.L_loop_i_2:
    # Zero row_F
    xorq %rdi, %rdi
.L_zero_vec_loop_2:
    vmovupd %ymm10, (%r10,%rdi,8)
    addq $4, %rdi
    cmpq %r8, %rdi
    jb .L_zero_vec_loop_2
    movq %r8, %rdi
    shlq $2, %rdi
.L_zero_rem_loop_2:
    cmpq %r15, %rdi
    jae .L_zero_done_2
    vmovsd %xmm10, (%r10,%rdi,8)
    incq %rdi
    jmp .L_zero_rem_loop_2
.L_zero_done_2:

    # Reset row_D to D_base
    movq 32(%rsp), %rcx

    xorq %rsi, %rsi             # k = 0
.L_loop_k_2:
    vmovsd (%rax,%rsi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq %rdi, %rdi
.L_loop_j_vec_2:
    vmovupd (%rcx,%rdi,8), %ymm1
    vmovupd (%r10,%rdi,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rdi,8)
    addq $4, %rdi
    cmpq %r8, %rdi
    jb .L_loop_j_vec_2

    movq %r8, %rdi
    shlq $2, %rdi
.L_loop_j_rem_2:
    cmpq %r15, %rdi
    jae .L_rem_done_2
    vmovsd (%rcx,%rdi,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r10,%rdi,8), %xmm1, %xmm2
    vmovsd %xmm2, (%r10,%rdi,8)
    incq %rdi
    jmp .L_loop_j_rem_2
.L_rem_done_2:

    addq %r11, %rcx             # row_D += stride_D
    incq %rsi
    cmpq %rbx, %rsi
    jb .L_loop_k_2

    addq %r9, %rax              # row_C += stride_C
    addq %r11, %r10             # row_F += stride_F
    incq %rdx
    cmpq %r13, %rdx
    jb .L_loop_i_2

    # ========== Third multiplication: G = E * F ==========
    # ni = %r12, nj = %r13, nl = %r15
    # E_base = %rbp, F_base = 16(%rsp), G_base = 40(%rsp)
    # stride_E = %r10, stride_F = %r11, stride_G = %r11
    # nl_vec already in %r8
    movq %rbp, %rax             # row_E = E_base
    movq 40(%rsp), %r9          # row_G = G_base

    xorq %rdx, %rdx             # i = 0
.L_loop_i_3:
    # Zero row_G
    xorq %rdi, %rdi
.L_zero_vec_loop_3:
    vmovupd %ymm10, (%r9,%rdi,8)
    addq $4, %rdi
    cmpq %r8, %rdi
    jb .L_zero_vec_loop_3
    movq %r8, %rdi
    shlq $2, %rdi
.L_zero_rem_loop_3:
    cmpq %r15, %rdi
    jae .L_zero_done_3
    vmovsd %xmm10, (%r9,%rdi,8)
    incq %rdi
    jmp .L_zero_rem_loop_3
.L_zero_done_3:

    # Reset row_F to F_base
    movq 16(%rsp), %rcx

    xorq %rsi, %rsi             # k = 0
.L_loop_k_3:
    vmovsd (%rax,%rsi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq %rdi, %rdi
.L_loop_j_vec_3:
    vmovupd (%rcx,%rdi,8), %ymm1
    vmovupd (%r9,%rdi,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rdi,8)
    addq $4, %rdi
    cmpq %r8, %rdi
    jb .L_loop_j_vec_3

    movq %r8, %rdi
    shlq $2, %rdi
.L_loop_j_rem_3:
    cmpq %r15, %rdi
    jae .L_rem_done_3
    vmovsd (%rcx,%rdi,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r9,%rdi,8), %xmm1, %xmm2
    vmovsd %xmm2, (%r9,%rdi,8)
    incq %rdi
    jmp .L_loop_j_rem_3
.L_rem_done_3:

    addq %r11, %rcx             # row_F += stride_F
    incq %rsi
    cmpq %r13, %rsi
    jb .L_loop_k_3

    addq %r10, %rax             # row_E += stride_E
    addq %r11, %r9              # row_G += stride_G
    incq %rdx
    cmpq %r12, %rdx
    jb .L_loop_i_3

    # Epilogue: restore stack and callee-saved registers
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm3, .-mm3
