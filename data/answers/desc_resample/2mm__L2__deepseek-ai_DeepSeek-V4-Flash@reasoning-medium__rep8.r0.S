    .text
    .globl mm2
mm2:
    # Load stack arguments B, C, D before touching the stack
    mov 8(%rsp), %rax          # B
    mov 16(%rsp), %r10         # C
    mov 24(%rsp), %r11         # D

    # Prologue: save callee-saved registers, set up frame
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp

    # Store all arguments in the stack frame for later use
    mov %rdi, -8(%rbp)         # ni
    mov %rsi, -16(%rbp)        # nj
    mov %rdx, -24(%rbp)        # nk
    mov %rcx, -32(%rbp)        # nl
    movsd %xmm0, -40(%rbp)     # alpha
    movsd %xmm1, -48(%rbp)     # beta
    mov %r8, -56(%rbp)         # tmp
    mov %r9, -64(%rbp)         # A
    mov %rax, -72(%rbp)        # B
    mov %r10, -80(%rbp)        # C
    mov %r11, -88(%rbp)        # D

    # Load sizes into callee-saved registers
    mov -8(%rbp), %r12         # ni
    mov -16(%rbp), %r13        # nj
    mov -24(%rbp), %r14        # nk
    mov -32(%rbp), %r15        # nl

    # -------------------------------------------------------------
    # Part 1: tmp = alpha * A * B
    # -------------------------------------------------------------
    mov -64(%rbp), %r9         # A
    mov -72(%rbp), %r10        # B
    mov -56(%rbp), %r11        # tmp

    xor %r8d, %r8d             # i = 0
.L1_i_loop:
    cmp %r12, %r8
    jge .L1_end_i

    # tmp_i = tmp + i*nj
    mov %r8, %rax
    imul %r13, %rax
    lea (%r11,%rax,8), %rdi    # rdi = tmp_i

    # Zero the tmp row (length nj)
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r13, %rcx             # remaining = nj
    xor %eax, %eax             # byte offset = 0
.L1_zero_j:
    cmp $4, %rcx
    jl .L1_zero_rem
    vmovupd %ymm0, (%rdi,%rax)
    add $32, %rax
    sub $4, %rcx
    jmp .L1_zero_j
.L1_zero_rem:
    test %rcx, %rcx
    jz .L1_zero_done
    movsd %xmm0, (%rdi,%rax)
    add $8, %rax
    dec %rcx
    jmp .L1_zero_rem
.L1_zero_done:

    # A_i = A + i*nk
    mov %r8, %rax
    imul %r14, %rax
    lea (%r9,%rax,8), %rsi     # rsi = A_i

    xor %edx, %edx             # k = 0
.L1_k_loop:
    cmp %r14, %rdx
    jge .L1_k_end

    # a = A_i[k]
    movsd (%rsi,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1  # broadcast a

    # B_row = B + k*nj
    mov %rdx, %rax
    imul %r13, %rax
    lea (%r10,%rax,8), %rcx    # rcx = B_row

    # Inner j loop, vectorized by 4
    xor %ebx, %ebx             # j = 0
    mov %r13, %rax             # remaining = nj
.L1_j_vec:
    cmp $4, %rax
    jl .L1_j_rem
    vmovupd (%rdi,%rbx,8), %ymm2   # tmp_i[j..j+3]
    vmovupd (%rcx,%rbx,8), %ymm3   # B[k][j..j+3]
    vmulpd %ymm1, %ymm3, %ymm3     # a * B
    vaddpd %ymm3, %ymm2, %ymm2     # tmp += a*B
    vmovupd %ymm2, (%rdi,%rbx,8)
    add $4, %rbx
    sub $4, %rax
    jmp .L1_j_vec
.L1_j_rem:
    test %rax, %rax
    jz .L1_j_done
    movsd (%rdi,%rbx,8), %xmm2
    movsd (%rcx,%rbx,8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rdi,%rbx,8)
    inc %rbx
    dec %rax
    jmp .L1_j_rem
.L1_j_done:

    inc %rdx
    jmp .L1_k_loop
.L1_k_end:

    # Multiply tmp_i by alpha
    vbroadcastsd -40(%rbp), %ymm1   # alpha
    mov %r13, %rax             # remaining = nj
    xor %ebx, %ebx             # j = 0
.L1_alpha_vec:
    cmp $4, %rax
    jl .L1_alpha_rem
    vmovupd (%rdi,%rbx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rbx,8)
    add $4, %rbx
    sub $4, %rax
    jmp .L1_alpha_vec
.L1_alpha_rem:
    test %rax, %rax
    jz .L1_alpha_done
    movsd (%rdi,%rbx,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rdi,%rbx,8)
    inc %rbx
    dec %rax
    jmp .L1_alpha_rem
.L1_alpha_done:

    inc %r8
    jmp .L1_i_loop
.L1_end_i:

    # -------------------------------------------------------------
    # Part 2: D = tmp * C + beta * D
    # -------------------------------------------------------------
    mov -56(%rbp), %rsi        # tmp
    mov -80(%rbp), %rdi        # C
    mov -88(%rbp), %rdx        # D

    xor %r8d, %r8d             # i = 0
.L2_i_loop:
    cmp %r12, %r8
    jge .L2_end_i

    # tmp_i = tmp + i*nj
    mov %r8, %rax
    imul %r13, %rax
    lea (%rsi,%rax,8), %r9     # r9 = tmp_i

    # D_i = D + i*nl
    mov %r8, %rax
    imul %r15, %rax
    lea (%rdx,%rax,8), %r10    # r10 = D_i

    # D_i *= beta
    vbroadcastsd -48(%rbp), %ymm1  # beta
    mov %r15, %rax             # remaining = nl
    xor %ebx, %ebx             # l = 0
.L2_beta_vec:
    cmp $4, %rax
    jl .L2_beta_rem
    vmovupd (%r10,%rbx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rbx,8)
    add $4, %rbx
    sub $4, %rax
    jmp .L2_beta_vec
.L2_beta_rem:
    test %rax, %rax
    jz .L2_beta_done
    movsd (%r10,%rbx,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r10,%rbx,8)
    inc %rbx
    dec %rax
    jmp .L2_beta_rem
.L2_beta_done:

    xor %ecx, %ecx             # j = 0
.L2_j_loop:
    cmp %r13, %rcx
    jge .L2_j_end

    # t = tmp_i[j], broadcast
    movsd (%r9,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # C_j = C + j*nl
    mov %rcx, %rax
    imul %r15, %rax
    lea (%rdi,%rax,8), %r11    # r11 = C_j

    # D_i += t * C_j (vectorized over l)
    mov %r15, %rax             # remaining = nl
    xor %ebx, %ebx             # l = 0
.L2_l_vec:
    cmp $4, %rax
    jl .L2_l_rem
    vmovupd (%r11,%rbx,8), %ymm2   # C_j[l..l+3]
    vmulpd %ymm0, %ymm2, %ymm2     # t * C_j
    vmovupd (%r10,%rbx,8), %ymm3   # D_i[l..l+3]
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%rbx,8)
    add $4, %rbx
    sub $4, %rax
    jmp .L2_l_vec
.L2_l_rem:
    test %rax, %rax
    jz .L2_l_done
    movsd (%r11,%rbx,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd (%r10,%rbx,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r10,%rbx,8)
    inc %rbx
    dec %rax
    jmp .L2_l_rem
.L2_l_done:

    inc %rcx
    jmp .L2_j_loop
.L2_j_end:

    inc %r8
    jmp .L2_i_loop
.L2_end_i:

    # Epilogue
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
