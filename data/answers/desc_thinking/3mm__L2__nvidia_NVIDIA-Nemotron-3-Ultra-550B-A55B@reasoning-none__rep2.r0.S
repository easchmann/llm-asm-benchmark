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
    # r9  = E,  [rsp+8] = A, [rsp+16] = B,
    # [rsp+24] = F, [rsp+32] = C, [rsp+40] = D, [rsp+48] = G

    pushq %rbp
    movq %rsp, %rbp

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r15   # ni
    movq %rsi, %r14   # nj
    movq %rdx, %r13   # nk
    movq %rcx, %r12   # nl
    movq %r8, %r11    # nm
    movq %r9, %r10    # E

    movq 16(%rbp), %r9    # A
    movq 24(%rbp), %r8    # B
    movq 32(%rbp), %rdi   # F
    movq 40(%rbp), %rsi   # C
    movq 48(%rbp), %rdx   # D
    movq 56(%rbp), %rcx   # G

    # ------------------------------------------------------------
    # Compute E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # ------------------------------------------------------------
    testq %r15, %r15
    je 2f
1:  # loop over i (ni)
    movq %r15, %rbx
    decq %rbx
    imulq %r14, %rbx
    movq %r10, %rdi       # E + i*nj
    leaq (%rdi,%rbx,8), %rdi  # end pointer for E row
    movq %r9, %rsi        # A + i*nk
    leaq (%rsi,%r13,8), %rsi  # end pointer for A row
    testq %r14, %r14
    je 1f
    movq %r14, %rbx
    xorl %eax, %eax
    pxor %xmm0, %xmm0
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7
2:  # inner loop over k (nk)
    movq %r8, %rcx        # B
    leaq (%rcx,%r14,8), %rcx # B + k*nj
    vmovapd (%rsi), %ymm8
    vmovapd 32(%rsi), %ymm9
    vmovapd 64(%rsi), %ymm10
    vmovapd 96(%rsi), %ymm11
    vfmadd231pd (%rcx), %ymm8, %ymm0
    vfmadd231pd 32(%rcx), %ymm9, %ymm1
    vfmadd231pd 64(%rcx), %ymm10, %ymm2
    vfmadd231pd 96(%rcx), %ymm11, %ymm3
    vmovapd 128(%rsi), %ymm8
    vmovapd 160(%rsi), %ymm9
    vmovapd 192(%rsi), %ymm10
    vmovapd 224(%rsi), %ymm11
    vfmadd231pd 128(%rcx), %ymm8, %ymm4
    vfmadd231pd 160(%rcx), %ymm9, %ymm5
    vfmadd231pd 192(%rcx), %ymm10, %ymm6
    vfmadd231pd 224(%rcx), %ymm11, %ymm7
    addq $16, %rsi
    addq $16, %rcx
    cmpq %rsi, %rdi
    jne 2b
    vmovapd %ymm0, (%rdi)
    vmovapd %ymm1, 32(%rdi)
    vmovapd %ymm2, 64(%rdi)
    vmovapd %ymm3, 96(%rdi)
    vmovapd %ymm4, 128(%rdi)
    vmovapd %ymm5, 160(%rdi)
    vmovapd %ymm6, 192(%rdi)
    vmovapd %ymm7, 224(%rdi)
1:  addq %r13, %r9
    decq %r15
    jne 1b

    # ------------------------------------------------------------
    # Compute F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # ------------------------------------------------------------
    movq %r14, %r15       # nj
    movq %r11, %r13       # nm
    movq %r12, %r14       # nl
    movq %rdi, %r10       # F
    movq %rsi, %r9        # C
    movq %rdx, %r8        # D
    testq %r15, %r15
    je 2f
1:  # loop over j (nj)
    movq %r15, %rbx
    decq %rbx
    imulq %r14, %rbx
    movq %r10, %rdi       # F + j*nl
    leaq (%rdi,%rbx,8), %rdi  # end pointer for F row
    movq %r9, %rsi        # C + j*nm
    leaq (%rsi,%r13,8), %rsi  # end pointer for C row
    testq %r14, %r14
    je 1f
    movq %r14, %rbx
    xorl %eax, %eax
    pxor %xmm0, %xmm0
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7
2:  # inner loop over m (nm)
    movq %r8, %rcx        # D
    leaq (%rcx,%r14,8), %rcx # D + m*nl
    vmovapd (%rsi), %ymm8
    vmovapd 32(%rsi), %ymm9
    vmovapd 64(%rsi), %ymm10
    vmovapd 96(%rsi), %ymm11
    vfmadd231pd (%rcx), %ymm8, %ymm0
    vfmadd231pd 32(%rcx), %ymm9, %ymm1
    vfmadd231pd 64(%rcx), %ymm10, %ymm2
    vfmadd231pd 96(%rcx), %ymm11, %ymm3
    vmovapd 128(%rsi), %ymm8
    vmovapd 160(%rsi), %ymm9
    vmovapd 192(%rsi), %ymm10
    vmovapd 224(%rsi), %ymm11
    vfmadd231pd 128(%rcx), %ymm8, %ymm4
    vfmadd231pd 160(%rcx), %ymm9, %ymm5
    vfmadd231pd 192(%rcx), %ymm10, %ymm6
    vfmadd231pd 224(%rcx), %ymm11, %ymm7
    addq $16, %rsi
    addq $16, %rcx
    cmpq %rsi, %rdi
    jne 2b
    vmovapd %ymm0, (%rdi)
    vmovapd %ymm1, 32(%rdi)
    vmovapd %ymm2, 64(%rdi)
    vmovapd %ymm3, 96(%rdi)
    vmovapd %ymm4, 128(%rdi)
    vmovapd %ymm5, 160(%rdi)
    vmovapd %ymm6, 192(%rdi)
    vmovapd %ymm7, 224(%rdi)
1:  addq %r13, %r9
    decq %r15
    jne 1b

    # ------------------------------------------------------------
    # Compute G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # ------------------------------------------------------------
    movq 16(%rbp), %r15   # ni (original)
    movq %r12, %r14       # nl
    movq %rcx, %r10       # G
    movq 16(%rbp), %r9    # E (original)
    movq 32(%rbp), %r8    # F (original)
    testq %r15, %r15
    je 2f
1:  # loop over i (ni)
    movq %r15, %rbx
    decq %rbx
    imulq %r14, %rbx
    movq %r10, %rdi       # G + i*nl
    leaq (%rdi,%rbx,8), %rdi  # end pointer for G row
    movq %r9, %rsi        # E + i*nj
    testq %r14, %r14
    je 1f
    movq %r14, %rbx
    xorl %eax, %eax
    pxor %xmm0, %xmm0
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7
2:  # inner loop over j (nj)
    movq %r8, %rcx        # F
    leaq (%rcx,%r14,8), %rcx # F + j*nl
    vmovapd (%rsi), %ymm8
    vmovapd 32(%rsi), %ymm9
    vmovapd 64(%rsi), %ymm10
    vmovapd 96(%rsi), %ymm11
    vfmadd231pd (%rcx), %ymm8, %ymm0
    vfmadd231pd 32(%rcx), %ymm9, %ymm1
    vfmadd231pd 64(%rcx), %ymm10, %ymm2
    vfmadd231pd 96(%rcx), %ymm11, %ymm3
    vmovapd 128(%rsi), %ymm8
    vmovapd 160(%rsi), %ymm9
    vmovapd 192(%rsi), %ymm10
    vmovapd 224(%rsi), %ymm11
    vfmadd231pd 128(%rcx), %ymm8, %ymm4
    vfmadd231pd 160(%rcx), %ymm9, %ymm5
    vfmadd231pd 192(%rcx), %ymm10, %ymm6
    vfmadd231pd 224(%rcx), %ymm11, %ymm7
    addq $16, %rsi
    addq $16, %rcx
    cmpq %rsi, %rdi
    jne 2b
    vmovapd %ymm0, (%rdi)
    vmovapd %ymm1, 32(%rdi)
    vmovapd %ymm2, 64(%rdi)
    vmovapd %ymm3, 96(%rdi)
    vmovapd %ymm4, 128(%rdi)
    vmovapd %ymm5, 160(%rdi)
    vmovapd %ymm6, 192(%rdi)
    vmovapd %ymm7, 224(%rdi)
1:  addq %r14, %r9
    decq %r15
    jne 1b

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
