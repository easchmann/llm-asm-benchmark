.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers and set up frame pointer
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # Allocate 40 bytes of stack space for saved bases (16-byte aligned)
    subq $40, %rsp

    # Save sizes to callee-saved registers
    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl
    movq %r8, %rbx       # nm
    # %r9 = E_base (6th argument)

    # Stack arguments (offsets from %rbp):
    # 16(%rbp): A_base
    # 24(%rbp): B_base
    # 32(%rbp): F_base
    # 40(%rbp): C_base
    # 48(%rbp): D_base
    # 56(%rbp): G_base

    # ------------------------------------------------------------
    # First multiplication: E = A * B   (ni x nk) * (nk x nj)
    # ------------------------------------------------------------
    movq 16(%rbp), %r10      # A_base
    movq 24(%rbp), %r11      # B_base
    # %r9 = E_base

    xorq %rax, %rax          # i = 0
.L_i_loop1:
    cmpq %r12, %rax
    jge .L_i_loop1_end

    # base_E_row = E_base + i * nj * 8
    movq %r9, %rsi
    movq %rax, %r8
    imulq %r13, %r8
    leaq (%r9,%r8,8), %rsi

    # Zero row of E (length nj)
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rcx, %rcx
.L_zero_vec1:
    leaq 4(%rcx), %r8
    cmpq %r13, %r8
    jg .L_zero_scalar1
    vmovupd %ymm0, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp .L_zero_vec1
.L_zero_scalar1:
    cmpq %r13, %rcx
    jge .L_zero_done1
    vmovq %xmm0, (%rsi,%rcx,8)
    incq %rcx
    jmp .L_zero_scalar1
.L_zero_done1:

    # ptr_A = A_base + i * nk * 8
    movq %rax, %r8
    imulq %r14, %r8
    leaq (%r10,%r8,8), %r8

    # Save A_base (%r10) to stack so we can use %r10 as scratch in inner loops
    movq %r10, 8(%rsp)

    # ptr_B_row = B_base
    movq %r11, %rdx

    xorq %rdi, %rdi          # k = 0
.L_k_loop1:
    cmpq %r14, %rdi
    jge .L_k_loop1_end

    vmovsd (%r8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq %rcx, %rcx          # j = 0
.L_vec_loop1:
    leaq 4(%rcx), %r10       # use %r10 as scratch for limit check
    cmpq %r13, %r10
    jg .L_scalar_loop1

    vmovupd (%rdx,%rcx,8), %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp .L_vec_loop1

.L_scalar_loop1:
    cmpq %r13, %rcx
    jge .L_k_loop1_next

    vmovsd (%rdx,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rsi,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp .L_scalar_loop1

.L_k_loop1_next:
    addq $8, %r8                    # ptr_A += 8
    leaq (%rdx,%r13,8), %rdx        # ptr_B_row += nj * 8
    incq %rdi
    jmp .L_k_loop1

.L_k_loop1_end:
    # Restore A_base
    movq 8(%rsp), %r10

    incq %rax
    jmp .L_i_loop1

.L_i_loop1_end:

    # Save E_base to stack for later use in third multiplication
    movq %r9, 0(%rsp)

    # ------------------------------------------------------------
    # Second multiplication: F = C * D   (nj x nm) * (nm x nl)
    # ------------------------------------------------------------
    movq 32(%rbp), %r9       # F_base
    movq 40(%rbp), %r10      # C_base
    movq 48(%rbp), %r11      # D_base

    xorq %rax, %rax          # i = 0
.L_i_loop2:
    cmpq %r13, %rax
    jge .L_i_loop2_end

    # base_F_row = F_base + i * nl * 8
    movq %r9, %rsi
    movq %rax, %r8
    imulq %r15, %r8
    leaq (%r9,%r8,8), %rsi

    # Zero row of F (length nl)
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rcx, %rcx
.L_zero_vec2:
    leaq 4(%rcx), %r8
    cmpq %r15, %r8
    jg .L_zero_scalar2
    vmovupd %ymm0, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp .L_zero_vec2
.L_zero_scalar2:
    cmpq %r15, %rcx
    jge .L_zero_done2
    vmovq %xmm0, (%rsi,%rcx,8)
    incq %rcx
    jmp .L_zero_scalar2
.L_zero_done2:

    # ptr_C = C_base + i * nm * 8
    movq %rax, %r8
    imulq %rbx, %r8
    leaq (%r10,%r8,8), %r8

    # Save C_base (%r10) to stack
    movq %r10, 8(%rsp)

    # ptr_D_row = D_base
    movq %r11, %rdx

    xorq %rdi, %rdi          # k = 0
.L_k_loop2:
    cmpq %rbx, %rdi
    jge .L_k_loop2_end

    vmovsd (%r8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq %rcx, %rcx
.L_vec_loop2:
    leaq 4(%rcx), %r10       # use %r10 as scratch
    cmpq %r15, %r10
    jg .L_scalar_loop2

    vmovupd (%rdx,%rcx,8), %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp .L_vec_loop2

.L_scalar_loop2:
    cmpq %r15, %rcx
    jge .L_k_loop2_next

    vmovsd (%rdx,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rsi,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp .L_scalar_loop2

.L_k_loop2_next:
    addq $8, %r8
    leaq (%rdx,%r15,8), %rdx        # ptr_D_row += nl * 8
    incq %rdi
    jmp .L_k_loop2

.L_k_loop2_end:
    # Restore C_base
    movq 8(%rsp), %r10

    incq %rax
    jmp .L_i_loop2

.L_i_loop2_end:

    # ------------------------------------------------------------
    # Third multiplication: G = E * F   (ni x nj) * (nj x nl)
    # ------------------------------------------------------------
    # Restore E_base from stack
    movq 0(%rsp), %r9         # E_base
    movq 32(%rbp), %r10       # F_base
    movq 56(%rbp), %r11       # G_base

    xorq %rax, %rax        # i = 0
.L_i_loop3:
    cmpq %r12, %rax
    jge .L_i_loop3_end

    # base_G_row = G_base + i * nl * 8
    movq %r11, %rsi
    movq %rax, %r8
    imulq %r15, %r8
    leaq (%r11,%r8,8), %rsi

    # Zero row of G (length nl)
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rcx, %rcx
.L_zero_vec3:
    leaq 4(%rcx), %r8
    cmpq %r15, %r8
    jg .L_zero_scalar3
    vmovupd %ymm0, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp .L_zero_vec3
.L_zero_scalar3:
    cmpq %r15, %rcx
    jge .L_zero_done3
    vmovq %xmm0, (%rsi,%rcx,8)
    incq %rcx
    jmp .L_zero_scalar3
.L_zero_done3:

    # ptr_E = E_base + i * nj * 8
    movq %rax, %r8
    imulq %r13, %r8
    leaq (%r9,%r8,8), %r8

    # Save F_base (%r10) to stack
    movq %r10, 8(%rsp)

    # ptr_F_row = F_base
    movq %r10, %rdx

    xorq %rdi, %rdi        # k = 0
.L_k_loop3:
    cmpq %r13, %rdi
    jge .L_k_loop3_end

    vmovsd (%r8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq %rcx, %rcx
.L_vec_loop3:
    leaq 4(%rcx), %r10       # use %r10 as scratch
    cmpq %r15, %r10
    jg .L_scalar_loop3

    vmovupd (%rdx,%rcx,8), %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp .L_vec_loop3

.L_scalar_loop3:
    cmpq %r15, %rcx
    jge .L_k_loop3_next

    vmovsd (%rdx,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rsi,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp .L_scalar_loop3

.L_k_loop3_next:
    addq $8, %r8
    leaq (%rdx,%r15,8), %rdx        # ptr_F_row += nl * 8
    incq %rdi
    jmp .L_k_loop3

.L_k_loop3_end:
    # Restore F_base
    movq 8(%rsp), %r10

    incq %rax
    jmp .L_i_loop3

.L_i_loop3_end:

    vzeroupper

    # Epilogue: deallocate stack space and restore registers
    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
