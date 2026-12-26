.section .rodata
.align 32
mask4: .long 0, 1, 2, 3, -1, -1, -1, -1
mask3: .long 0, 1, 2, -1, -1, -1, -1, -1
mask2: .long 0, 1, -1, -1, -1, -1, -1, -1
mask1: .long 0, -1, -1, -1, -1, -1, -1, -1

.text
.global mm3
.align 16
mm3:
    # System V AMD64 ABI:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9  = E
    # stack: [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G

    pushq %rbp
    movq %rsp, %rbp

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r15   # ni
    movq %rsi, %r14   # nj
    movq %rdx, %r13   # nk
    movq %rcx, %r12   # nl
    movq %r8,  %r11   # nm
    movq %r9,  %r10   # E

    # Load stack arguments (rbp-relative, accounting for pushes: rbp, rbx, r12, r13, r14, r15 = 48 bytes)
    movq 56(%rbp), %r9    # A
    movq 64(%rbp), %r8    # B
    movq 72(%rbp), %rdi   # F
    movq 80(%rbp), %rsi   # C
    movq 88(%rbp), %rdx   # D
    movq 96(%rbp), %rcx   # G

    # ------------------------------------------------------------
    # Compute E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # A in %r9, B in %r8, E in %r10, nk in %r13, nj in %r14, ni in %r15
    # ------------------------------------------------------------
    testq %r15, %r15
    je .L_E_done
.L_E_i_loop:
    # rsi = E + i*nj (row start)
    movq %r10, %rsi
    imulq %r14, %r15
    leaq (%rsi,%r15,8), %rsi
    subq %r14, %r15  # restore ni
    # rdi = A + i*nk
    movq %r9, %rdi
    imulq %r13, %r15
    leaq (%rdi,%r15,8), %rdi
    subq %r13, %r15

    testq %r14, %r14
    je .L_E_i_next
    # Process nj columns in chunks of 4 (AVX2 = 4 doubles)
    movq %r14, %rbx
    andq $-4, %rbx
    jz .L_E_tail

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
.L_E_k_loop:
    movq %r8, %rcx        # B
    imulq %r14, %r13
    leaq (%rcx,%r13,8), %rcx  # B + k*nj
    subq %r14, %r13

    vmovapd (%rdi), %ymm4
    vfmadd231pd (%rcx), %ymm4, %ymm0
    vfmadd231pd 32(%rcx), %ymm4, %ymm1
    vfmadd231pd 64(%rcx), %ymm4, %ymm2
    vfmadd231pd 96(%rcx), %ymm4, %ymm3

    addq $8, %rdi
    addq $8, %rcx
    decq %r13
    jne .L_E_k_loop

    vmovapd %ymm0, (%rsi)
    vmovapd %ymm1, 32(%rsi)
    vmovapd %ymm2, 64(%rsi)
    vmovapd %ymm3, 96(%rsi)

.L_E_tail:
    # Handle remaining 1-3 columns
    movq %r14, %rbx
    andq $3, %rbx
    jz .L_E_i_next

    movq %r10, %rsi
    imulq %r14, %r15
    leaq (%rsi,%r15,8), %rsi
    subq %r14, %r15
    movq %r9, %rdi
    imulq %r13, %r15
    leaq (%rdi,%r15,8), %rdi
    subq %r13, %r15

    xorl %eax, %eax
.L_E_tail_j:
    vxorpd %xmm0, %xmm0, %xmm0
    movq %r8, %rcx
    imulq %r14, %r13
    leaq (%rcx,%r13,8), %rcx
    subq %r14, %r13
.L_E_tail_k:
    vmovsd (%rdi), %xmm1
    vmulsd (%rcx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rdi
    addq $8, %rcx
    decq %r13
    jne .L_E_tail_k
    vmovsd %xmm0, (%rsi)
    addq $8, %rsi
    decq %rbx
    jne .L_E_tail_j

.L_E_i_next:
    decq %r15
    jne .L_E_i_loop
.L_E_done:

    # ------------------------------------------------------------
    # Compute F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # C in %rsi, D in %rdx, F in %rdi, nm in %r11, nl in %r12, nj in %r14
    # ------------------------------------------------------------
    testq %r14, %r14
    je .L_F_done
.L_F_j_loop:
    # rsi = F + j*nl
    movq %rdi, %rsi
    imulq %r12, %r14
    leaq (%rsi,%r14,8), %rsi
    subq %r12, %r14
    # rdi = C + j*nm
    movq 80(%rbp), %rdi   # C (reload original)
    imulq %r11, %r14
    leaq (%rdi,%r14,8), %rdi
    subq %r11, %r14

    testq %r12, %r12
    je .L_F_j_next
    movq %r12, %rbx
    andq $-4, %rbx
    jz .L_F_tail

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
.L_F_m_loop:
    movq %rdx, %rcx       # D
    imulq %r12, %r11
    leaq (%rcx,%r11,8), %rcx  # D + m*nl
    subq %r12, %r11

    vmovapd (%rdi), %ymm4
    vfmadd231pd (%rcx), %ymm4, %ymm0
    vfmadd231pd 32(%rcx), %ymm4, %ymm1
    vfmadd231pd 64(%rcx), %ymm4, %ymm2
    vfmadd231pd 96(%rcx), %ymm4, %ymm3

    addq $8, %rdi
    addq $8, %rcx
    decq %r11
    jne .L_F_m_loop

    vmovapd %ymm0, (%rsi)
    vmovapd %ymm1, 32(%rsi)
    vmovapd %ymm2, 64(%rsi)
    vmovapd %ymm3, 96(%rsi)

.L_F_tail:
    movq %r12, %rbx
    andq $3, %rbx
    jz .L_F_j_next

    movq %rdi, %rsi
    imulq %r12, %r14
    leaq (%rsi,%r14,8), %rsi
    subq %r12, %r14
    movq 80(%rbp), %rdi
    imulq %r11, %r14
    leaq (%rdi,%r14,8), %rdi
    subq %r11, %r14

    xorl %eax, %eax
.L_F_tail_l:
    vxorpd %xmm0, %xmm0, %xmm0
    movq %rdx, %rcx
    imulq %r12, %r11
    leaq (%rcx,%r11,8), %rcx
    subq %r12, %r11
.L_F_tail_m:
    vmovsd (%rdi), %xmm1
    vmulsd (%rcx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rdi
    addq $8, %rcx
    decq %r11
    jne .L_F_tail_m
    vmovsd %xmm0, (%rsi)
    addq $8, %rsi
    decq %rbx
    jne .L_F_tail_l

.L_F_j_next:
    decq %r14
    jne .L_F_j_loop
.L_F_done:

    # ------------------------------------------------------------
    # Compute G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # E in %r10, F in %rdi (original F), G in %rcx, nj in %r14, nl in %r12, ni in %r15
    # ------------------------------------------------------------
    movq 72(%rbp), %rdi   # F (original pointer)
    movq 56(%rbp), %r9    # E (original pointer)
    testq %r15, %r15
    je .L_G_done
.L_G_i_loop:
    # rsi = G + i*nl
    movq %rcx, %rsi
    imulq %r12, %r15
    leaq (%rsi,%r15,8), %rsi
    subq %r12, %r15
    # rdi = E + i*nj
    movq %r9, %rdi
    imulq %r14, %r15
    leaq (%rdi,%r15,8), %rdi
    subq %r14, %r15

    testq %r12, %r12
    je .L_G_i_next
    movq %r12, %rbx
    andq $-4, %rbx
    jz .L_G_tail

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
.L_G_j_loop:
    movq 72(%rbp), %r8    # F
    imulq %r12, %r14
    leaq (%r8,%r14,8), %r8  # F + j*nl
    subq %r12, %r14

    vmovapd (%rdi), %ymm4
    vfmadd231pd (%r8), %ymm4, %ymm0
    vfmadd231pd 32(%r8), %ymm4, %ymm1
    vfmadd231pd 64(%r8), %ymm4, %ymm2
    vfmadd231pd 96(%r8), %ymm4, %ymm3

    addq $8, %rdi
    addq $8, %r8
    decq %r14
    jne .L_G_j_loop

    vmovapd %ymm0, (%rsi)
    vmovapd %ymm1, 32(%rsi)
    vmovapd %ymm2, 64(%rsi)
    vmovapd %ymm3, 96(%rsi)

.L_G_tail:
    movq %r12, %rbx
    andq $3, %rbx
    jz .L_G_i_next

    movq %rcx, %rsi
    imulq %r12, %r15
    leaq (%rsi,%r15,8), %rsi
    subq %r12, %r15
    movq %r9, %rdi
    imulq %r14, %r15
    leaq (%rdi,%r15,8), %rdi
    subq %r14, %r15

    xorl %eax, %eax
.L_G_tail_l:
    vxorpd %xmm0, %xmm0, %xmm0
    movq 72(%rbp), %r8
    imulq %r12, %r14
    leaq (%r8,%r14,8), %r8
    subq %r12, %r14
.L_G_tail_j:
    vmovsd (%rdi), %xmm1
    vmulsd (%r8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rdi
    addq $8, %r8
    decq %r14
    jne .L_G_tail_j
    vmovsd %xmm0, (%rsi)
    addq $8, %rsi
    decq %rbx
    jne .L_G_tail_l

.L_G_i_next:
    decq %r15
    jne .L_G_i_loop
.L_G_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

