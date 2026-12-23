.text
.globl mm3
.type mm3, @function

.macro MUL_MAT rows_reg, cols_reg, common_reg, M_ptr, N_ptr, O_ptr
    mov \M_ptr, %r8           # M_base
    mov \N_ptr, %r9           # N_base
    mov \O_ptr, %r10          # O_base
    mov \cols_reg, %r11
    shl $3, %r11              # %r11 = cols * 8
    xor %rsi, %rsi            # i = 0
.L_i_loop_%=:
    # Compute O_row_ptr = O_base + i * cols*8
    mov %rsi, %rax
    imul %r11, %rax
    add %r10, %rax            # %rax = O_row_ptr
    xor %rdi, %rdi            # j = 0
.L_j_loop_%=:
    # Check if j+4 <= cols
    mov \cols_reg, %rcx
    sub $4, %rcx
    cmp %rdi, %rcx
    jl .L_remainder_%=        # if j > cols-4, go to remainder
    # Vector block for 4 columns
    vxorpd %ymm0, %ymm0, %ymm0
    lea (%r9, %rdi, 8), %rdx  # N_row_ptr = N_base + j*8
    xor %rcx, %rcx            # k = 0
.L_k_loop_%=:
    vmovsd (%r8, %rcx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add %r11, %rdx            # N_row_ptr += cols*8
    inc %rcx
    cmp \common_reg, %rcx
    jne .L_k_loop_%=
    vmovupd %ymm0, (%rax, %rdi, 8)
    add $4, %rdi
    jmp .L_j_loop_%=
.L_remainder_%=:
    cmp %rdi, \cols_reg
    jge .L_end_j_%=
    # Scalar dot product for column j
    vxorpd %xmm0, %xmm0, %xmm0
    lea (%r9, %rdi, 8), %rdx
    xor %rcx, %rcx
.L_scalar_k_loop_%=:
    vmovsd (%r8, %rcx, 8), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add %r11, %rdx
    inc %rcx
    cmp \common_reg, %rcx
    jne .L_scalar_k_loop_%=
    vmovsd %xmm0, (%rax, %rdi, 8)
    inc %rdi
    jmp .L_remainder_%=
.L_end_j_%=:
    inc %rsi
    lea (%r8, \common_reg, 8), %r8   # M_row_ptr += common*8
    cmp \rows_reg, %rsi
    jne .L_i_loop_%=
.L_end_i_%=:
.endm

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Save register arguments
    mov %rdi, %rbx    # ni
    mov %rsi, %r12    # nj
    mov %rdx, %r13    # nk
    mov %rcx, %r14    # nl
    mov %r8, %r15     # nm
    mov %r9, -48(%rbp) # E pointer

    # E = A * B
    MUL_MAT %rbx, %r12, %r13, 16(%rbp), 24(%rbp), -48(%rbp)
    # F = C * D
    MUL_MAT %r12, %r14, %r15, 40(%rbp), 48(%rbp), 32(%rbp)
    # G = E * F
    MUL_MAT %rbx, %r14, %r12, -48(%rbp), 32(%rbp), 56(%rbp)

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
