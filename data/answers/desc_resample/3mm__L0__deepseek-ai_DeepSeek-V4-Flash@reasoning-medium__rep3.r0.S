/* mm3 implementation for x86-64 Linux, AT&T syntax */
.text
.globl mm3
.type mm3, @function
mm3:
    # prologue
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp

    # save arguments
    mov %rdi, -48(%rbp)      # ni
    mov %rsi, -56(%rbp)      # nj
    mov %rdx, -64(%rbp)      # nk
    mov %rcx, -72(%rbp)      # nl
    mov %r8,  -80(%rbp)      # nm
    mov %r9,  -88(%rbp)      # E
    mov 16(%rbp), %rax
    mov %rax, -96(%rbp)      # A
    mov 24(%rbp), %rax
    mov %rax, -104(%rbp)     # B
    mov 32(%rbp), %rax
    mov %rax, -112(%rbp)     # F
    mov 40(%rbp), %rax
    mov %rax, -120(%rbp)     # C
    mov 48(%rbp), %rax
    mov %rax, -128(%rbp)     # D
    mov 56(%rbp), %rax
    mov %rax, -136(%rbp)     # G

    # load sizes into callee-saved registers
    mov -48(%rbp), %r12      # ni
    mov -56(%rbp), %r13      # nj
    mov -64(%rbp), %r14      # nk
    mov -72(%rbp), %r15      # nl
    mov -80(%rbp), %rbx      # nm

    # ======================= E = A * B =======================
    xor %r8d, %r8d                  # i = 0
.Louter_i_E:
    cmpq %r12, %r8
    jge .Ldone_i_E
    # compute E_row = E + i*nj*8
    mov %r8, %rax
    imul %r13, %rax
    shl $3, %rax
    add -88(%rbp), %rax             # E_row

    # zero row
    xor %r10d, %r10d                # j = 0
    mov %r13, %r11                  # nj
    shr $2, %r11                    # nj/4
    test %r11, %r11
    jz .Lzero_rem_E
.Lzero_vec_E:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r10,8)
    add $4, %r10
    dec %r11
    jnz .Lzero_vec_E
.Lzero_rem_E:
    mov %r13, %r11
    and $3, %r11
    test %r11, %r11
    jz .Lzero_done_E
.Lzero_scalar_E:
    movq $0, (%rax,%r10,8)
    inc %r10
    dec %r11
    jnz .Lzero_scalar_E
.Lzero_done_E:

    # k-loop over nk
    xor %r9d, %r9d                  # k = 0
.Lk_loop_E:
    cmpq %r14, %r9
    jge .Ldone_k_E
    # a_ptr = A + (i*nk + k)*8
    mov %r8, %rdx
    imul %r14, %rdx
    add %r9, %rdx
    shl $3, %rdx
    add -96(%rbp), %rdx             # a_ptr
    vbroadcastsd (%rdx), %ymm1      # a (broadcast)

    # B_row = B + k*nj*8
    mov %r9, %rdx
    imul %r13, %rdx
    shl $3, %rdx
    add -104(%rbp), %rdx            # B_row

    # vector part over j (4 doubles at a time)
    xor %r10d, %r10d                # j = 0
    mov %r13, %r11
    shr $2, %r11                    # vector count
    test %r11, %r11
    jz .Lscalar_loop_E
.Lvec_loop_E:
    vmovupd (%rdx,%r10,8), %ymm0    # b = B[k][j..j+3]
    vmovupd (%rax,%r10,8), %ymm2    # e = E[i][j..j+3]
    vfmadd231pd %ymm0, %ymm1, %ymm2 # e += a * b
    vmovupd %ymm2, (%rax,%r10,8)    # store e
    add $4, %r10
    dec %r11
    jnz .Lvec_loop_E

    # scalar remainder over j
.Lscalar_loop_E:
    mov %r13, %r11
    and $3, %r11
    test %r11, %r11
    jz .Ldone_k_loop_E
.Lscalar_each_E:
    vmovsd (%rax,%r10,8), %xmm2     # e
    vmovsd (%rdx,%r10,8), %xmm0     # b
    vfmadd231sd %xmm0, %xmm1, %xmm2 # e += a * b
    vmovsd %xmm2, (%rax,%r10,8)
    inc %r10
    dec %r11
    jnz .Lscalar_each_E
.Ldone_k_loop_E:
    inc %r9
    jmp .Lk_loop_E
.Ldone_k_E:
    inc %r8
    jmp .Louter_i_E
.Ldone_i_E:

    # ======================= F = C * D =======================
    xor %r8d, %r8d                  # i = 0 (row index for C/F)
.Louter_i_F:
    cmpq %r13, %r8                  # nj
    jge .Ldone_i_F
    # F_row = F + i*nl*8
    mov %r8, %rax
    imul %r15, %rax
    shl $3, %rax
    add -112(%rbp), %rax            # F_row

    # zero row
    xor %r10d, %r10d
    mov %r15, %r11                  # nl
    shr $2, %r11
    test %r11, %r11
    jz .Lzero_rem_F
.Lzero_vec_F:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r10,8)
    add $4, %r10
    dec %r11
    jnz .Lzero_vec_F
.Lzero_rem_F:
    mov %r15, %r11
    and $3, %r11
    test %r11, %r11
    jz .Lzero_done_F
.Lzero_scalar_F:
    movq $0, (%rax,%r10,8)
    inc %r10
    dec %r11
    jnz .Lzero_scalar_F
.Lzero_done_F:

    # k-loop over nm
    xor %r9d, %r9d                  # k = 0
.Lk_loop_F:
    cmpq %rbx, %r9                  # nm
    jge .Ldone_k_F
    # c_ptr = C + (i*nm + k)*8
    mov %r8, %rdx
    imul %rbx, %rdx
    add %r9, %rdx
    shl $3, %rdx
    add -120(%rbp), %rdx            # c_ptr
    vbroadcastsd (%rdx), %ymm1      # c (broadcast)

    # D_row = D + k*nl*8
    mov %r9, %rdx
    imul %r15, %rdx
    shl $3, %rdx
    add -128(%rbp), %rdx            # D_row

    # vector part over j
    xor %r10d, %r10d                # j = 0
    mov %r15, %r11
    shr $2, %r11
    test %r11, %r11
    jz .Lscalar_loop_F
.Lvec_loop_F:
    vmovupd (%rdx,%r10,8), %ymm0    # d = D[k][j..j+3]
    vmovupd (%rax,%r10,8), %ymm2    # f = F[i][j..j+3]
    vfmadd231pd %ymm0, %ymm1, %ymm2 # f += c * d
    vmovupd %ymm2, (%rax,%r10,8)
    add $4, %r10
    dec %r11
    jnz .Lvec_loop_F

    # scalar remainder
.Lscalar_loop_F:
    mov %r15, %r11
    and $3, %r11
    test %r11, %r11
    jz .Ldone_k_loop_F
.Lscalar_each_F:
    vmovsd (%rax,%r10,8), %xmm2     # f
    vmovsd (%rdx,%r10,8), %xmm0     # d
    vfmadd231sd %xmm0, %xmm1, %xmm2 # f += c * d
    vmovsd %xmm2, (%rax,%r10,8)
    inc %r10
    dec %r11
    jnz .Lscalar_each_F
.Ldone_k_loop_F:
    inc %r9
    jmp .Lk_loop_F
.Ldone_k_F:
    inc %r8
    jmp .Louter_i_F
.Ldone_i_F:

    # ======================= G = E * F =======================
    xor %r8d, %r8d                  # i = 0
.Louter_i_G:
    cmpq %r12, %r8                  # ni
    jge .Ldone_i_G
    # G_row = G + i*nl*8
    mov %r8, %rax
    imul %r15, %rax
    shl $3, %rax
    add -136(%rbp), %rax            # G_row

    # zero row
    xor %r10d, %r10d
    mov %r15, %r11                  # nl
    shr $2, %r11
    test %r11, %r11
    jz .Lzero_rem_G
.Lzero_vec_G:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r10,8)
    add $4, %r10
    dec %r11
    jnz .Lzero_vec_G
.Lzero_rem_G:
    mov %r15, %r11
    and $3, %r11
    test %r11, %r11
    jz .Lzero_done_G
.Lzero_scalar_G:
    movq $0, (%rax,%r10,8)
    inc %r10
    dec %r11
    jnz .Lzero_scalar_G
.Lzero_done_G:

    # k-loop over nj
    xor %r9d, %r9d                  # k = 0
.Lk_loop_G:
    cmpq %r13, %r9                  # nj
    jge .Ldone_k_G
    # e_ptr = E + (i*nj + k)*8
    mov %r8, %rdx
    imul %r13, %rdx
    add %r9, %rdx
    shl $3, %rdx
    add -88(%rbp), %rdx             # e_ptr
    vbroadcastsd (%rdx), %ymm1      # e (broadcast)

    # F_row = F + k*nl*8
    mov %r9, %rdx
    imul %r15, %rdx
    shl $3, %rdx
    add -112(%rbp), %rdx            # F_row

    # vector part over j
    xor %r10d, %r10d                # j = 0
    mov %r15, %r11
    shr $2, %r11
    test %r11, %r11
    jz .Lscalar_loop_G
.Lvec_loop_G:
    vmovupd (%rdx,%r10,8), %ymm0    # f = F[k][j..j+3]
    vmovupd (%rax,%r10,8), %ymm2    # g = G[i][j..j+3]
    vfmadd231pd %ymm0, %ymm1, %ymm2 # g += e * f
    vmovupd %ymm2, (%rax,%r10,8)
    add $4, %r10
    dec %r11
    jnz .Lvec_loop_G

    # scalar remainder
.Lscalar_loop_G:
    mov %r15, %r11
    and $3, %r11
    test %r11, %r11
    jz .Ldone_k_loop_G
.Lscalar_each_G:
    vmovsd (%rax,%r10,8), %xmm2     # g
    vmovsd (%rdx,%r10,8), %xmm0     # f
    vfmadd231sd %xmm0, %xmm1, %xmm2 # g += e * f
    vmovsd %xmm2, (%rax,%r10,8)
    inc %r10
    dec %r11
    jnz .Lscalar_each_G
.Ldone_k_loop_G:
    inc %r9
    jmp .Lk_loop_G
.Ldone_k_G:
    inc %r8
    jmp .Louter_i_G
.Ldone_i_G:

    # epilogue
    vzeroupper
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size mm3, .-mm3
