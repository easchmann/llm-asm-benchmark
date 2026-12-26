.text
.globl mm3
.type mm3, @function
mm3:
    # Save callee-saved registers and set up frame
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx
    subq $64, %rsp

    # Store pointers and dimensions in stack locals
    # Offsets (from rbp):
    #   -48 : E
    #   -56 : A
    #   -64 : B
    #   -72 : F
    #   -80 : C
    #   -88 : D
    #   -96 : G
    movq %r9, -48(%rbp)           # E
    movq 16(%rbp), %rax           # A
    movq %rax, -56(%rbp)
    movq 24(%rbp), %rax           # B
    movq %rax, -64(%rbp)
    movq 32(%rbp), %rax           # F
    movq %rax, -72(%rbp)
    movq 40(%rbp), %rax           # C
    movq %rax, -80(%rbp)
    movq 48(%rbp), %rax           # D
    movq %rax, -88(%rbp)
    movq 56(%rbp), %rax           # G
    movq %rax, -96(%rbp)

    # Dimensions:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = nm
    movq %rdi, %r12   # ni
    movq %rsi, %r13   # nj
    movq %rdx, %r14   # nk
    movq %rcx, %r15   # nl
    movq %r8,  %rbx   # nm

    # =====================
    # Compute E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # =====================
    xorq %rax, %rax               # i = 0
.L_E_i_loop:
    cmpq %r12, %rax
    jge .L_E_i_done

    # rdx = i * nk
    movq %rax, %rdx
    imulq %r14, %rdx

    xorq %r10, %r10               # j = 0
.L_E_j_loop:
    cmpq %r13, %r10
    jge .L_E_j_done

    # rsi = A_base + i*nk*8  (row pointer)
    movq -56(%rbp), %rcx
    leaq (%rcx, %rdx, 8), %rsi

    # r8 = B_base + j*8     (column pointer)
    movq -64(%rbp), %rdi
    leaq (%rdi, %r10, 8), %r8

    # sum = 0.0
    xorpd %xmm0, %xmm0

    # r9 = nj*8 (stride for B column)
    movq %r13, %r9
    shlq $3, %r9

    # k = 0
    xorq %r11, %r11
.L_E_k_loop:
    cmpq %r14, %r11
    jge .L_E_k_done

    movsd (%rsi), %xmm1           # A[i*nk + k]
    movsd (%r8),  %xmm2           # B[k*nj + j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rsi                 # next A element
    addq %r9, %r8                 # next B row (stride nj*8)
    incq %r11
    jmp .L_E_k_loop
.L_E_k_done:

    # E[i*nj + j] = sum
    movq %rax, %rcx
    imulq %r13, %rcx              # i*nj
    addq %r10, %rcx               # + j
    movq -48(%rbp), %rdi          # E_base
    movsd %xmm0, (%rdi, %rcx, 8)

    incq %r10
    jmp .L_E_j_loop
.L_E_j_done:

    incq %rax
    jmp .L_E_i_loop
.L_E_i_done:

    # =====================
    # Compute F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # =====================
    xorq %rax, %rax               # i (rows of C) = 0
.L_F_i_loop:
    cmpq %r13, %rax               # i < nj
    jge .L_F_i_done

    # rdx = i * nm
    movq %rax, %rdx
    imulq %rbx, %rdx

    xorq %r10, %r10               # j = 0
.L_F_j_loop:
    cmpq %r15, %r10               # j < nl
    jge .L_F_j_done

    # rsi = C_base + i*nm*8  (row pointer)
    movq -80(%rbp), %rcx
    leaq (%rcx, %rdx, 8), %rsi

    # r8 = D_base + j*8      (column pointer)
    movq -88(%rbp), %rdi
    leaq (%rdi, %r10, 8), %r8

    # sum = 0.0
    xorpd %xmm0, %xmm0

    # r9 = nl*8 (stride for D column)
    movq %r15, %r9
    shlq $3, %r9

    # k = 0
    xorq %r11, %r11
.L_F_k_loop:
    cmpq %rbx, %r11               # k < nm
    jge .L_F_k_done

    movsd (%rsi), %xmm1           # C[i*nm + k]
    movsd (%r8),  %xmm2           # D[k*nl + j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rsi
    addq %r9, %r8
    incq %r11
    jmp .L_F_k_loop
.L_F_k_done:

    # F[i*nl + j] = sum
    movq %rax, %rcx
    imulq %r15, %rcx              # i*nl
    addq %r10, %rcx               # + j
    movq -72(%rbp), %rdi          # F_base
    movsd %xmm0, (%rdi, %rcx, 8)

    incq %r10
    jmp .L_F_j_loop
.L_F_j_done:

    incq %rax
    jmp .L_F_i_loop
.L_F_i_done:

    # =====================
    # Compute G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # =====================
    xorq %rax, %rax               # i = 0
.L_G_i_loop:
    cmpq %r12, %rax               # i < ni
    jge .L_G_i_done

    # rdx = i * nj
    movq %rax, %rdx
    imulq %r13, %rdx

    xorq %r10, %r10               # j = 0
.L_G_j_loop:
    cmpq %r15, %r10               # j < nl
    jge .L_G_j_done

    # rsi = E_base + i*nj*8  (row pointer)
    movq -48(%rbp), %rcx
    leaq (%rcx, %rdx, 8), %rsi

    # r8 = F_base + j*8      (column pointer)
    movq -72(%rbp), %rdi
    leaq (%rdi, %r10, 8), %r8

    # sum = 0.0
    xorpd %xmm0, %xmm0

    # r9 = nl*8 (stride for F column)
    movq %r15, %r9
    shlq $3, %r9

    # k = 0
    xorq %r11, %r11
.L_G_k_loop:
    cmpq %r13, %r11               # k < nj
    jge .L_G_k_done

    movsd (%rsi), %xmm1           # E[i*nj + k]
    movsd (%r8),  %xmm2           # F[k*nl + j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rsi
    addq %r9, %r8
    incq %r11
    jmp .L_G_k_loop
.L_G_k_done:

    # G[i*nl + j] = sum
    movq %rax, %rcx
    imulq %r15, %rcx              # i*nl
    addq %r10, %rcx               # + j
    movq -96(%rbp), %rdi          # G_base
    movsd %xmm0, (%rdi, %rcx, 8)

    incq %r10
    jmp .L_G_j_loop
.L_G_j_done:

    incq %rax
    jmp .L_G_i_loop
.L_G_i_done:

    # Epilogue
    addq $64, %rsp
    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
.size mm3, .-mm3
