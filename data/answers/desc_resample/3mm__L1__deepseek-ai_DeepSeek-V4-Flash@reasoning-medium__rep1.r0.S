/* mm3 assembly implementation */
    .text
    .globl mm3
mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save arguments
    movq %rdi, %rbx          # ni
    movq %rsi, %r12          # nj
    movq %rdx, %r13          # nk
    movq %rcx, 0(%rsp)       # nl
    movq %r8, 8(%rsp)        # nm
    movq %r9, %rbp           # E

    # Load stack arguments into local slots
    movq 120(%rsp), %rax     # A
    movq %rax, 16(%rsp)
    movq 128(%rsp), %rax     # B
    movq %rax, 24(%rsp)
    movq 136(%rsp), %rax     # F
    movq %rax, 32(%rsp)
    movq 144(%rsp), %rax     # C
    movq %rax, 40(%rsp)
    movq 152(%rsp), %rax     # D
    movq %rax, 48(%rsp)
    movq 160(%rsp), %rax     # G
    movq %rax, 56(%rsp)

    # --- Compute E = A * B (ni x nj) ---
    movq 16(%rsp), %r14      # A base
    movq 24(%rsp), %r15      # B base
    xorq %rdi, %rdi          # i = 0
.L_E_i:
    cmpq %rbx, %rdi
    jae .L_E_done

    # e_row_start = E + i*nj*8
    movq %rdi, %r8
    imulq %r12, %r8          # i*nj
    shlq $3, %r8             # *8
    addq %rbp, %r8           # start pointer

    # zero row
    vxorps %ymm0, %ymm0, %ymm0
    movq %r8, %r10           # current
    movq %r12, %r11          # j = nj
.L_E_zero:
    testq %r11, %r11
    jz .L_E_zero_done
    cmpq $4, %r11
    jb .L_E_zero_scalar
    vmovups %ymm0, (%r10)
    addq $32, %r10
    subq $4, %r11
    jmp .L_E_zero
.L_E_zero_scalar:
    vmovsd %xmm0, (%r10)
    addq $8, %r10
    decq %r11
    jmp .L_E_zero
.L_E_zero_done:

    # k loop
    xorq %rcx, %rcx          # k = 0
.L_E_k:
    cmpq %r13, %rcx
    jae .L_E_k_done

    # a_scalar = A[i*nk + k]
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    leaq (%r14,%rax,8), %rax
    vmovsd (%rax), %xmm1
    vbroadcastsd %xmm1, %ymm2

    # b_row = B + k*nj*8
    movq %rcx, %rax
    imulq %r12, %rax
    leaq (%r15,%rax,8), %r9

    # reset e_row current to start
    movq %r8, %r10
    movq %r12, %r11          # j = nj
.L_E_j:
    testq %r11, %r11
    jz .L_E_j_done
    cmpq $4, %r11
    jb .L_E_j_scalar

    vmovupd (%r9), %ymm3
    vmovupd (%r10), %ymm4
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)

    addq $32, %r9
    addq $32, %r10
    subq $4, %r11
    jmp .L_E_j

.L_E_j_scalar:
    vmovsd (%r9), %xmm5
    vmovsd (%r10), %xmm6
    vmulsd %xmm1, %xmm5, %xmm5
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r10)
    addq $8, %r9
    addq $8, %r10
    decq %r11
    jmp .L_E_j

.L_E_j_done:
    incq %rcx
    jmp .L_E_k
.L_E_k_done:
    incq %rdi
    jmp .L_E_i
.L_E_done:

    # --- Compute F = C * D (nj x nl) ---
    movq 32(%rsp), %r9       # F base
    movq 40(%rsp), %r14      # C base
    movq 48(%rsp), %r15      # D base
    movq 0(%rsp), %r13       # nl
    movq 8(%rsp), %rsi       # nm

    xorq %rdi, %rdi          # i = 0
.L_F_i:
    cmpq %r12, %rdi
    jae .L_F_done

    # f_row_start = F + i*nl*8
    movq %rdi, %r8
    imulq %r13, %r8
    shlq $3, %r8
    addq %r9, %r8

    # zero row
    vxorps %ymm0, %ymm0, %ymm0
    movq %r8, %r10
    movq %r13, %r11
.L_F_zero:
    testq %r11, %r11
    jz .L_F_zero_done
    cmpq $4, %r11
    jb .L_F_zero_scalar
    vmovups %ymm0, (%r10)
    addq $32, %r10
    subq $4, %r11
    jmp .L_F_zero
.L_F_zero_scalar:
    vmovsd %xmm0, (%r10)
    addq $8, %r10
    decq %r11
    jmp .L_F_zero
.L_F_zero_done:

    # k loop (over nm)
    xorq %rcx, %rcx
.L_F_k:
    cmpq %rsi, %rcx
    jae .L_F_k_done

    # c_scalar = C[i*nm + k]
    movq %rdi, %rax
    imulq %rsi, %rax
    addq %rcx, %rax
    leaq (%r14,%rax,8), %rax
    vmovsd (%rax), %xmm1
    vbroadcastsd %xmm1, %ymm2

    # d_row = D + k*nl*8
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rdx

    # reset f_row current to start
    movq %r8, %r10
    movq %r13, %r11
.L_F_j:
    testq %r11, %r11
    jz .L_F_j_done
    cmpq $4, %r11
    jb .L_F_j_scalar

    vmovupd (%rdx), %ymm3
    vmovupd (%r10), %ymm4
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)

    addq $32, %rdx
    addq $32, %r10
    subq $4, %r11
    jmp .L_F_j

.L_F_j_scalar:
    vmovsd (%rdx), %xmm5
    vmovsd (%r10), %xmm6
    vmulsd %xmm1, %xmm5, %xmm5
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r10)
    addq $8, %rdx
    addq $8, %r10
    decq %r11
    jmp .L_F_j

.L_F_j_done:
    incq %rcx
    jmp .L_F_k
.L_F_k_done:
    incq %rdi
    jmp .L_F_i
.L_F_done:

    # --- Compute G = E * F (ni x nl) ---
    movq 56(%rsp), %rsi      # G base
    movq 0(%rsp), %r13       # nl
    # rbp = E, r9 = F (still valid)

    xorq %rdi, %rdi          # i = 0
.L_G_i:
    cmpq %rbx, %rdi
    jae .L_G_done

    # g_row_start = G + i*nl*8
    movq %rdi, %r8
    imulq %r13, %r8
    shlq $3, %r8
    addq %rsi, %r8

    # zero row
    vxorps %ymm0, %ymm0, %ymm0
    movq %r8, %r10
    movq %r13, %r11
.L_G_zero:
    testq %r11, %r11
    jz .L_G_zero_done
    cmpq $4, %r11
    jb .L_G_zero_scalar
    vmovups %ymm0, (%r10)
    addq $32, %r10
    subq $4, %r11
    jmp .L_G_zero
.L_G_zero_scalar:
    vmovsd %xmm0, (%r10)
    addq $8, %r10
    decq %r11
    jmp .L_G_zero
.L_G_zero_done:

    # k loop (over nj)
    xorq %rcx, %rcx
.L_G_k:
    cmpq %r12, %rcx
    jae .L_G_k_done

    # e_scalar = E[i*nj + k]
    movq %rdi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%rbp,%rax,8), %rax
    vmovsd (%rax), %xmm1
    vbroadcastsd %xmm1, %ymm2

    # f_row = F + k*nl*8
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%r9,%rax,8), %rdx

    # reset g_row current to start
    movq %r8, %r10
    movq %r13, %r11
.L_G_j:
    testq %r11, %r11
    jz .L_G_j_done
    cmpq $4, %r11
    jb .L_G_j_scalar

    vmovupd (%rdx), %ymm3
    vmovupd (%r10), %ymm4
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)

    addq $32, %rdx
    addq $32, %r10
    subq $4, %r11
    jmp .L_G_j

.L_G_j_scalar:
    vmovsd (%rdx), %xmm5
    vmovsd (%r10), %xmm6
    vmulsd %xmm1, %xmm5, %xmm5
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r10)
    addq $8, %rdx
    addq $8, %r10
    decq %r11
    jmp .L_G_j

.L_G_j_done:
    incq %rcx
    jmp .L_G_k
.L_G_k_done:
    incq %rdi
    jmp .L_G_i
.L_G_done:

    # Epilogue
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
