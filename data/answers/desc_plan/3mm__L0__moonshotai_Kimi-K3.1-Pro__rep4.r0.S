    .text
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
    subq $48, %rsp

    movq %rdi, -48(%rbp)       # ni
    movq %rsi, -56(%rbp)       # nj
    movq %rdx, -64(%rbp)       # nk
    movq %rcx, -72(%rbp)       # nl
    movq %r8,  -80(%rbp)       # nm
    movq %r9,  -88(%rbp)       # E

    # E = A * B
    movq -48(%rbp), %r12       # R = ni
    movq -56(%rbp), %r13       # N = nj
    movq -64(%rbp), %r14       # K = nk
    movq %r13, %r15
    salq $3, %r15              # 8 * nj
    movq %r14, %rbx
    salq $3, %rbx              # 8 * nk
    movq %r13, %rcx
    andq $-4, %rcx             # vector column bound
    movq 16(%rbp), %r8         # current A row
    movq 24(%rbp), %r9         # B
    movq -88(%rbp), %r10       # current E row
    xorl %r11d, %r11d

.Lmm3_e_row:
    cmpq %r12, %r11
    jge .Lmm3_e_done
    xorl %edi, %edi

.Lmm3_e_vec_test:
    cmpq %rcx, %rdi
    jge .Lmm3_e_tail_test
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r8, %rax
    leaq (%r9,%rdi,8), %rdx
    xorl %esi, %esi

.Lmm3_e_vec_k:
    vbroadcastsd (%rax), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $8, %rax
    addq %r15, %rdx
    incq %rsi
    cmpq %r14, %rsi
    jl .Lmm3_e_vec_k

    vmovupd %ymm0, (%r10,%rdi,8)
    addq $4, %rdi
    jmp .Lmm3_e_vec_test

.Lmm3_e_tail_test:
    cmpq %r13, %rdi
    jge .Lmm3_e_row_done
    vxorpd %xmm0, %xmm0, %xmm0
    movq %r8, %rax
    leaq (%r9,%rdi,8), %rdx
    xorl %esi, %esi

.Lmm3_e_scalar_k:
    vmovsd (%rax), %xmm1
    vmulsd (%rdx), %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    addq $8, %rax
    addq %r15, %rdx
    incq %rsi
    cmpq %r14, %rsi
    jl .Lmm3_e_scalar_k

    vmovsd %xmm0, (%r10,%rdi,8)
    incq %rdi
    jmp .Lmm3_e_tail_test

.Lmm3_e_row_done:
    addq %rbx, %r8
    addq %r15, %r10
    incq %r11
    jmp .Lmm3_e_row

.Lmm3_e_done:
    # F = C * D
    movq -56(%rbp), %r12       # R = nj
    movq -72(%rbp), %r13       # N = nl
    movq -80(%rbp), %r14       # K = nm
    movq %r13, %r15
    salq $3, %r15              # 8 * nl
    movq %r14, %rbx
    salq $3, %rbx              # 8 * nm
    movq %r13, %rcx
    andq $-4, %rcx
    movq 40(%rbp), %r8         # current C row
    movq 48(%rbp), %r9         # D
    movq 32(%rbp), %r10        # current F row
    xorl %r11d, %r11d

.Lmm3_f_row:
    cmpq %r12, %r11
    jge .Lmm3_f_done
    xorl %edi, %edi

.Lmm3_f_vec_test:
    cmpq %rcx, %rdi
    jge .Lmm3_f_tail_test
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r8, %rax
    leaq (%r9,%rdi,8), %rdx
    xorl %esi, %esi

.Lmm3_f_vec_k:
    vbroadcastsd (%rax), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $8, %rax
    addq %r15, %rdx
    incq %rsi
    cmpq %r14, %rsi
    jl .Lmm3_f_vec_k

    vmovupd %ymm0, (%r10,%rdi,8)
    addq $4, %rdi
    jmp .Lmm3_f_vec_test

.Lmm3_f_tail_test:
    cmpq %r13, %rdi
    jge .Lmm3_f_row_done
    vxorpd %xmm0, %xmm0, %xmm0
    movq %r8, %rax
    leaq (%r9,%rdi,8), %rdx
    xorl %esi, %esi

.Lmm3_f_scalar_k:
    vmovsd (%rax), %xmm1
    vmulsd (%rdx), %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    addq $8, %rax
    addq %r15, %rdx
    incq %rsi
    cmpq %r14, %rsi
    jl .Lmm3_f_scalar_k

    vmovsd %xmm0, (%r10,%rdi,8)
    incq %rdi
    jmp .Lmm3_f_tail_test

.Lmm3_f_row_done:
    addq %rbx, %r8
    addq %r15, %r10
    incq %r11
    jmp .Lmm3_f_row

.Lmm3_f_done:
    # G = E * F
    movq -48(%rbp), %r12       # R = ni
    movq -72(%rbp), %r13       # N = nl
    movq -56(%rbp), %r14       # K = nj
    movq %r13, %r15
    salq $3, %r15              # 8 * nl
    movq %r14, %rbx
    salq $3, %rbx              # 8 * nj
    movq %r13, %rcx
    andq $-4, %rcx
    movq -88(%rbp), %r8        # current E row
    movq 32(%rbp), %r9         # F
    movq 56(%rbp), %r10        # current G row
    xorl %r11d, %r11d

.Lmm3_g_row:
    cmpq %r12, %r11
    jge .Lmm3_g_done
    xorl %edi, %edi

.Lmm3_g_vec_test:
    cmpq %rcx, %rdi
    jge .Lmm3_g_tail_test
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r8, %rax
    leaq (%r9,%rdi,8), %rdx
    xorl %esi, %esi

.Lmm3_g_vec_k:
    vbroadcastsd (%rax), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $8, %rax
    addq %r15, %rdx
    incq %rsi
    cmpq %r14, %rsi
    jl .Lmm3_g_vec_k

    vmovupd %ymm0, (%r10,%rdi,8)
    addq $4, %rdi
    jmp .Lmm3_g_vec_test

.Lmm3_g_tail_test:
    cmpq %r13, %rdi
    jge .Lmm3_g_row_done
    vxorpd %xmm0, %xmm0, %xmm0
    movq %r8, %rax
    leaq (%r9,%rdi,8), %rdx
    xorl %esi, %esi

.Lmm3_g_scalar_k:
    vmovsd (%rax), %xmm1
    vmulsd (%rdx), %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    addq $8, %rax
    addq %r15, %rdx
    incq %rsi
    cmpq %r14, %rsi
    jl .Lmm3_g_scalar_k

    vmovsd %xmm0, (%r10,%rdi,8)
    incq %rdi
    jmp .Lmm3_g_tail_test

.Lmm3_g_row_done:
    addq %rbx, %r8
    addq %r15, %r10
    incq %r11
    jmp .Lmm3_g_row

.Lmm3_g_done:
    vzeroupper
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
