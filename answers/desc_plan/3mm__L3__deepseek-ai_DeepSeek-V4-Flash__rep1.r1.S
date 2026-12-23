.globl mm3
.text

mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save arguments in stack frame
    movq %rdi, 0(%rsp)   # ni
    movq %rsi, 8(%rsp)   # nj
    movq %rdx, 16(%rsp)  # nk
    movq %rcx, 24(%rsp)  # nl
    movq %r8, 32(%rsp)   # nm
    movq %r9, 40(%rsp)   # E

    # Load pointer arguments from stack
    movq 64(%rsp), %rax  # A
    movq %rax, 48(%rsp)
    movq 72(%rsp), %rax  # B
    movq %rax, 56(%rsp)
    movq 80(%rsp), %rax  # F
    movq %rax, 64(%rsp)
    movq 88(%rsp), %rax  # C
    movq %rax, 72(%rsp)
    movq 96(%rsp), %rax  # D
    movq %rax, 80(%rsp)
    movq 104(%rsp), %rax # G
    movq %rax, 88(%rsp)

    # ---------- Compute E = A * B ----------
    movq 0(%rsp), %r12   # ni
    movq 8(%rsp), %r13   # nj
    movq 16(%rsp), %r14  # nk
    movq 48(%rsp), %rbx  # A
    movq 56(%rsp), %rbp  # B
    movq 40(%rsp), %r15  # E

    xorq %rax, %rax      # i = 0
.L_E_i_loop:
    cmpq %r12, %rax
    jae .L_E_i_done

    xorq %rcx, %rcx      # j = 0
.L_E_j_loop:
    cmpq %r13, %rcx
    jae .L_E_j_done

    # rsi = A + i*nk*8
    movq %rax, %rdx
    imulq %r14, %rdx
    leaq (%rbx,%rdx,8), %rsi

    # rdi = B + j*8
    leaq (%rbp,%rcx,8), %rdi

    # r8 = &E[i][j]
    movq %rax, %rdx
    imulq %r13, %rdx
    addq %rcx, %rdx
    leaq (%r15,%rdx,8), %r8

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator
    xorq %r9, %r9                # k = 0

.L_E_k_loop:
    cmpq %r14, %r9
    jae .L_E_k_done

    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $32, %rsi
    # stride for B column = nj*8 bytes
    movq %r13, %r10
    shlq $3, %r10
    addq %r10, %rdi
    addq $4, %r9
    jmp .L_E_k_loop

.L_E_k_done:
    # horizontal reduce ymm0 -> xmm3, store low double
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm1
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vaddpd %ymm1, %ymm2, %ymm3
    vmovsd %xmm3, (%r8)

    incq %rcx
    jmp .L_E_j_loop
.L_E_j_done:
    incq %rax
    jmp .L_E_i_loop
.L_E_i_done:

    # ---------- Compute F = C * D ----------
    movq 8(%rsp), %r12   # nj (rows of C/F)
    movq 24(%rsp), %r13  # nl (cols of D/F)
    movq 32(%rsp), %r14  # nm (inner)
    movq 72(%rsp), %rbx  # C
    movq 80(%rsp), %rbp  # D
    movq 64(%rsp), %r15  # F

    xorq %rax, %rax      # i = 0
.L_F_i_loop:
    cmpq %r12, %rax
    jae .L_F_i_done

    xorq %rcx, %rcx      # j = 0
.L_F_j_loop:
    cmpq %r13, %rcx
    jae .L_F_j_done

    # rsi = C + i*nm*8
    movq %rax, %rdx
    imulq %r14, %rdx
    leaq (%rbx,%rdx,8), %rsi

    # rdi = D + j*8
    leaq (%rbp,%rcx,8), %rdi

    # r8 = &F[i][j]
    movq %rax, %rdx
    imulq %r13, %rdx
    addq %rcx, %rdx
    leaq (%r15,%rdx,8), %r8

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r9, %r9

.L_F_k_loop:
    cmpq %r14, %r9
    jae .L_F_k_done

    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $32, %rsi
    movq %r13, %r10
    shlq $3, %r10
    addq %r10, %rdi
    addq $4, %r9
    jmp .L_F_k_loop

.L_F_k_done:
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm1
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vaddpd %ymm1, %ymm2, %ymm3
    vmovsd %xmm3, (%r8)

    incq %rcx
    jmp .L_F_j_loop
.L_F_j_done:
    incq %rax
    jmp .L_F_i_loop
.L_F_i_done:

    # ---------- Compute G = E * F ----------
    movq 0(%rsp), %r12   # ni
    movq 24(%rsp), %r13  # nl
    movq 8(%rsp), %r14   # nj (inner for G)
    movq 40(%rsp), %rbx  # E
    movq 64(%rsp), %rbp  # F
    movq 88(%rsp), %r15  # G

    xorq %rax, %rax      # i = 0
.L_G_i_loop:
    cmpq %r12, %rax
    jae .L_G_i_done

    xorq %rcx, %rcx      # j = 0
.L_G_j_loop:
    cmpq %r13, %rcx
    jae .L_G_j_done

    # rsi = E + i*nj*8
    movq %rax, %rdx
    imulq %r14, %rdx
    leaq (%rbx,%rdx,8), %rsi

    # rdi = F + j*8
    leaq (%rbp,%rcx,8), %rdi

    # r8 = &G[i][j]
    movq %rax, %rdx
    imulq %r13, %rdx
    addq %rcx, %rdx
    leaq (%r15,%rdx,8), %r8

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r9, %r9

.L_G_k_loop:
    cmpq %r14, %r9
    jae .L_G_k_done

    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $32, %rsi
    movq %r13, %r10
    shlq $3, %r10
    addq %r10, %rdi
    addq $4, %r9
    jmp .L_G_k_loop

.L_G_k_done:
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm1
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vaddpd %ymm1, %ymm2, %ymm3
    vmovsd %xmm3, (%r8)

    incq %rcx
    jmp .L_G_j_loop
.L_G_j_done:
    incq %rax
    jmp .L_G_i_loop
.L_G_i_done:

    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
