.text
.globl mm3
.type mm3, @function

.macro ZERO_MATRIX ptr, rows, cols
    movq \ptr, %rdi
    xorq %r8, %r8          # i = 0
.Lzero_\@_rows:
    cmpq \rows, %r8
    jge .Lzero_\@_done
    movq \cols, %r9
    # vector loop: cols/4
    movq %r9, %r10
    shrq $2, %r10
    testq %r10, %r10
    jz .Lzero_\@_tail
    xorq %r11, %r11
.Lzero_\@_vec:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r11,8)
    addq $4, %r11
    decq %r10
    jnz .Lzero_\@_vec
.Lzero_\@_tail:
    # remainder = cols & 3
    movq %r9, %r10
    andq $3, %r10
    testq %r10, %r10
    jz .Lzero_\@_next
    movq %r9, %r11
    subq %r10, %r11
.Lzero_\@_tail_loop:
    movq $0, (%rdi,%r11,8)
    incq %r11
    cmpq %r9, %r11
    jl .Lzero_\@_tail_loop
.Lzero_\@_next:
    leaq (%rdi,\cols,8), %rdi
    incq %r8
    jmp .Lzero_\@_rows
.Lzero_\@_done:
.endm

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $128, %rsp

    # Save arguments
    movq %rdi, -8(%rbp)      # ni
    movq %rsi, -16(%rbp)     # nj
    movq %rdx, -24(%rbp)     # nk
    movq %rcx, -32(%rbp)     # nl
    movq %r8, -40(%rbp)      # nm
    movq %r9, -48(%rbp)      # E
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)     # A
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)     # B
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)     # F
    movq 40(%rbp), %rax
    movq %rax, -80(%rbp)     # C
    movq 48(%rbp), %rax
    movq %rax, -88(%rbp)     # D
    movq 56(%rbp), %rax
    movq %rax, -96(%rbp)     # G
    movq %rbx, -104(%rbp)    # save original rbx (nm later)

    # Load dimensions
    movq -8(%rbp), %r12      # ni
    movq -16(%rbp), %r13     # nj
    movq -24(%rbp), %r14     # nk
    movq -32(%rbp), %r15     # nl

    # Zero E (ni x nj)
    ZERO_MATRIX -48(%rbp), %r12, %r13

    # Compute E = A * B
    movq -48(%rbp), %r8      # E
    movq -56(%rbp), %r9      # A
    movq -64(%rbp), %r10     # B
    xorq %r11, %r11          # i = 0
.L_e_loop_i:
    cmpq %r12, %r11
    jge .L_e_done
    # A_row = A + i*nk
    movq %r11, %rax
    imulq %r14, %rax
    leaq (%r9,%rax,8), %rsi
    # E_row = E + i*nj
    movq %r11, %rax
    imulq %r13, %rax
    leaq (%r8,%rax,8), %rdi
    # k loop
    xorq %rcx, %rcx          # k = 0
    movq %r10, %rdx          # B_ptr = B
.L_e_loop_k:
    cmpq %r14, %rcx
    jge .L_e_next_i
    vbroadcastsd (%rsi), %ymm0   # a = A[i][k]
    # vector loop over j (4 at a time)
    xorq %rbx, %rbx          # j = 0
    movq %r13, %rax
    shrq $2, %rax
    testq %rax, %rax
    jz .L_e_scalar_setup
.L_e_vec_j:
    vmovupd (%rdx,%rbx,8), %ymm1
    vmovupd (%rdi,%rbx,8), %ymm2
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rbx,8)
    addq $4, %rbx
    decq %rax
    jnz .L_e_vec_j
.L_e_scalar_setup:
    # tail for j remainder
    movq %r13, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .L_e_next_k
.L_e_scalar_j:
    movq (%rdx,%rbx,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm1
    movq (%rdi,%rbx,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movq %xmm2, (%rdi,%rbx,8)
    incq %rbx
    cmpq %r13, %rbx
    jl .L_e_scalar_j
.L_e_next_k:
    addq $8, %rsi            # A_row++
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %rdx          # B_ptr += nj*8
    incq %rcx
    jmp .L_e_loop_k
.L_e_next_i:
    incq %r11
    jmp .L_e_loop_i
.L_e_done:

    # Zero F (nj x nl)
    ZERO_MATRIX -72(%rbp), %r13, %r15

    # Compute F = C * D
    movq -72(%rbp), %r8      # F
    movq -80(%rbp), %r9      # C
    movq -88(%rbp), %r10     # D
    movq -104(%rbp), %rbx    # nm
    xorq %r11, %r11          # j = 0
.L_f_loop_j:
    cmpq %r13, %r11
    jge .L_f_done
    # C_row = C + j*nm
    movq %r11, %rax
    imulq %rbx, %rax
    leaq (%r9,%rax,8), %rsi
    # F_row = F + j*nl
    movq %r11, %rax
    imulq %r15, %rax
    leaq (%r8,%rax,8), %rdi
    # m loop
    xorq %rcx, %rcx          # m = 0
    movq %r10, %rdx          # D_ptr = D
.L_f_loop_m:
    cmpq %rbx, %rcx
    jge .L_f_next_j
    vbroadcastsd (%rsi), %ymm0   # c = C[j][m]
    # vector loop over l (4 at a time)
    xorq %r14, %r14          # l = 0
    movq %r15, %rax
    shrq $2, %rax
    testq %rax, %rax
    jz .L_f_scalar_setup
.L_f_vec_l:
    vmovupd (%rdx,%r14,8), %ymm1
    vmovupd (%rdi,%r14,8), %ymm2
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r14,8)
    addq $4, %r14
    decq %rax
    jnz .L_f_vec_l
.L_f_scalar_setup:
    # tail for l remainder
    movq %r15, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .L_f_next_m
.L_f_scalar_l:
    movq (%rdx,%r14,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm1
    movq (%rdi,%r14,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movq %xmm2, (%rdi,%r14,8)
    incq %r14
    cmpq %r15, %r14
    jl .L_f_scalar_l
.L_f_next_m:
    addq $8, %rsi            # C_row++
    movq %r15, %rax
    shlq $3, %rax
    addq %rax, %rdx          # D_ptr += nl*8
    incq %rcx
    jmp .L_f_loop_m
.L_f_next_j:
    incq %r11
    jmp .L_f_loop_j
.L_f_done:

    # Zero G (ni x nl)
    ZERO_MATRIX -96(%rbp), %r12, %r15

    # Compute G = E * F
    movq -48(%rbp), %r8      # E
    movq -72(%rbp), %r9      # F
    movq -96(%rbp), %r10     # G
    xorq %r11, %r11          # i = 0
.L_g_loop_i:
    cmpq %r12, %r11
    jge .L_g_done
    # E_row = E + i*nj
    movq %r11, %rax
    imulq %r13, %rax
    leaq (%r8,%rax,8), %rsi
    # G_row = G + i*nl
    movq %r11, %rax
    imulq %r15, %rax
    leaq (%r10,%rax,8), %rdi
    # j loop
    xorq %rcx, %rcx          # j = 0
.L_g_loop_j:
    cmpq %r13, %rcx
    jge .L_g_next_i
    vbroadcastsd (%rsi,%rcx,8), %ymm0   # e = E[i][j]
    # F_row = F + j*nl
    movq %rcx, %rax
    imulq %r15, %rax
    leaq (%r9,%rax,8), %rdx
    # vector loop over l (4 at a time)
    xorq %r14, %r14          # l = 0
    movq %r15, %rax
    shrq $2, %rax
    testq %rax, %rax
    jz .L_g_scalar_setup
.L_g_vec_l:
    vmovupd (%rdx,%r14,8), %ymm1
    vmovupd (%rdi,%r14,8), %ymm2
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r14,8)
    addq $4, %r14
    decq %rax
    jnz .L_g_vec_l
.L_g_scalar_setup:
    # tail for l remainder
    movq %r15, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .L_g_next_j
.L_g_scalar_l:
    movq (%rdx,%r14,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm1
    movq (%rdi,%r14,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movq %xmm2, (%rdi,%r14,8)
    incq %r14
    cmpq %r15, %r14
    jl .L_g_scalar_l
.L_g_next_j:
    incq %rcx
    jmp .L_g_loop_j
.L_g_next_i:
    incq %r11
    jmp .L_g_loop_i
.L_g_done:

    # Restore registers and return
    addq $128, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
