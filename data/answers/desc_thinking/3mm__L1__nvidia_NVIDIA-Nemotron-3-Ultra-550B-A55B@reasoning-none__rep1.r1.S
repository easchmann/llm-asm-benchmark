.section .text
.balign 16
.globl mm3
.type mm3, @function
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r8      # r8 = ni
    movq %rsi, %r9      # r9 = nj
    movq %rdx, %r10     # r10 = nk
    movq %rcx, %r11     # r11 = nl
    movq 8(%rbp), %r12  # r12 = nm
    movq 16(%rbp), %r13 # r13 = E
    movq 24(%rbp), %r14 # r14 = A
    movq 32(%rbp), %r15 # r15 = B
    movq 40(%rbp), %rdi # rdi = F
    movq 48(%rbp), %rsi # rsi = C
    movq 56(%rbp), %rdx # rdx = D
    movq 64(%rbp), %rcx # rcx = G

    # --- Compute E = A * B ---
    # A: ni x nk (r14), B: nk x nj (r15), E: ni x nj (r13)
    testq %r8, %r8
    jz .after_E
    testq %r9, %r9
    jz .after_E
    testq %r10, %r10
    jz .after_E

    xorq %rbp, %rbp     # i = 0
.outer_E:
    xorq %rbx, %rbx     # j = 0
.middle_E:
    vxorpd %ymm0, %ymm0, %ymm0 # sum = 0
    xorq %rdi, %rdi     # k = 0
.inner_E:
    cmpq %r10, %rdi
    jge .store_E
    # Load A[i][k] at A + i*nk + k
    movq %r14, %rax
    imulq %r10, %rbp    # i*nk
    addq %rbp, %rax
    addq %rdi, %rax
    vmovsd (%rax), %xmm1
    # Load B[k][j] at B + k*nj + j
    movq %r15, %rax
    imulq %r9, %rdi     # k*nj
    addq %rdi, %rax
    addq %rbx, %rax
    vmovsd (%rax), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdi
    jmp .inner_E
.store_E:
    # Store E[i][j] at E + i*nj + j
    movq %r13, %rax
    imulq %r9, %rbp     # i*nj
    addq %rbp, %rax
    addq %rbx, %rax
    vmovsd %xmm0, (%rax)
    incq %rbx
    cmpq %r9, %rbx
    jl .middle_E
    incq %rbp
    cmpq %r8, %rbp
    jl .outer_E

.after_E:
    # --- Compute F = C * D ---
    # C: nj x nm (rsi), D: nm x nl (rdx), F: nj x nl (rdi)
    testq %r9, %r9
    jz .after_F
    testq %r11, %r11
    jz .after_F
    testq %r12, %r12
    jz .after_F

    xorq %rbp, %rbp     # i = 0
.outer_F:
    xorq %rbx, %rbx     # j = 0
.middle_F:
    vxorpd %ymm0, %ymm0, %ymm0 # sum = 0
    xorq %r14, %r14     # k = 0
.inner_F:
    cmpq %r12, %r14
    jge .store_F
    # Load C[i][k] at C + i*nm + k
    movq %rsi, %rax
    imulq %r12, %rbp    # i*nm
    addq %rbp, %rax
    addq %r14, %rax
    vmovsd (%rax), %xmm1
    # Load D[k][j] at D + k*nl + j
    movq %rdx, %rax
    imulq %r11, %r14    # k*nl
    addq %r14, %rax
    addq %rbx, %rax
    vmovsd (%rax), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r14
    jmp .inner_F
.store_F:
    # Store F[i][j] at F + i*nl + j
    movq %rdi, %rax
    imulq %r11, %rbp    # i*nl
    addq %rbp, %rax
    addq %rbx, %rax
    vmovsd %xmm0, (%rax)
    incq %rbx
    cmpq %r11, %rbx
    jl .middle_F
    incq %rbp
    cmpq %r9, %rbp
    jl .outer_F

.after_F:
    # --- Compute G = E * F ---
    # E: ni x nj (r13), F: nj x nl (rdi), G: ni x nl (rcx)
    testq %r8, %r8
    jz .done
    testq %r11, %r11
    jz .done
    testq %r9, %r9
    jz .done

    xorq %rbp, %rbp     # i = 0
.outer_G:
    xorq %rbx, %rbx     # j = 0
.middle_G:
    vxorpd %ymm0, %ymm0, %ymm0 # sum = 0
    xorq %rsi, %rsi     # k = 0
.inner_G:
    cmpq %r9, %rsi
    jge .store_G
    # Load E[i][k] at E + i*nj + k
    movq %r13, %rax
    imulq %r9, %rbp     # i*nj
    addq %rbp, %rax
    addq %rsi, %rax
    vmovsd (%rax), %xmm1
    # Load F[k][j] at F + k*nl + j
    movq %rdi, %rax
    imulq %r11, %rsi    # k*nl
    addq %rsi, %rax
    addq %rbx, %rax
    vmovsd (%rax), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rsi
    jmp .inner_G
.store_G:
    # Store G[i][j] at G + i*nl + j
    movq %rcx, %rax
    imulq %r11, %rbp    # i*nl
    addq %rbp, %rax
    addq %rbx, %rax
    vmovsd %xmm0, (%rax)
    incq %rbx
    cmpq %r11, %rbx
    jl .middle_G
    incq %rbp
    cmpq %r8, %rbp
    jl .outer_G

.done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
