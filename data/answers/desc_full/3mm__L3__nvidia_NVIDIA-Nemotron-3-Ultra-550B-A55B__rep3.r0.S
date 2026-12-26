.text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Move arguments to callee-saved registers
    mov %rdi, %r12    # ni
    mov %rsi, %r13    # nj
    mov %rdx, %r14    # nk
    mov %rcx, %r15    # nl
    mov %r8, %rbx     # nm
    mov %r9, %rbp     # E

    # Stack offsets for remaining arguments (after 6 pushes, RSP points to saved r15):
    # 56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F, 80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G

    # ============================================================
    # First multiplication: E = A * B
    # ============================================================

    # Zero E (ni x nj)
    vxorpd %ymm0, %ymm0, %ymm0
    mov %rbp, %r8         # E base
    mov %r12, %rcx        # ni
    test %rcx, %rcx
    jz 1f
zero_E_i_loop:
    mov %r8, %r9
    mov %r13, %rax        # nj
    mov %rax, %r10
    shr $2, %rax
    test %rax, %rax
    jz zero_E_remainder
zero_E_vec_loop:
    vmovupd %ymm0, (%r9)
    add $32, %r9
    dec %rax
    jnz zero_E_vec_loop
zero_E_remainder:
    mov %r10, %rax
    and $3, %rax
    test %rax, %rax
    jz zero_E_next_row
    vxorpd %xmm1, %xmm1, %xmm1
zero_E_scalar_loop:
    vmovsd %xmm1, (%r9)
    add $8, %r9
    dec %rax
    jnz zero_E_scalar_loop
zero_E_next_row:
    mov %r13, %rax
    shl $3, %rax          # nj * 8
    add %rax, %r8
    dec %rcx
    jnz zero_E_i_loop
1:

    # Multiply E = A * B
    mov 56(%rsp), %rdi    # A_base
    mov 64(%rsp), %r10    # B_base

    mov %r14, %rax        # nk
    shl $3, %rax
    mov %rax, %r11        # A_row_stride
    mov %r13, %rax        # nj
    shl $3, %rax
    mov %rax, %rsi        # B_row_stride

    mov %rdi, %r8         # A_row_ptr
    mov %rbp, %r9         # E_row_ptr
    mov %r12, %rcx        # i_counter = ni

    sub $32, %rsp
    mov %r13, %rax
    shr $2, %rax
    mov %rax, (%rsp)      # vector_count
    mov %r13, %rax
    and $3, %rax
    mov %rax, 8(%rsp)     # remainder_count

mult_AB_i_loop:
    test %rcx, %rcx
    jz after_mult_AB

    mov %rsi, 16(%rsp)    # save B_row_stride
    mov %r11, 24(%rsp)    # save A_row_stride
    mov %r9, %r11         # hold E_row_ptr

    mov %r8, %rax         # A_elem_ptr
    mov %r10, %rdx        # B_row_ptr
    mov %r14, %rdi        # k_counter = nk

mult_AB_k_loop:
    test %rdi, %rdi
    jz mult_AB_next_i

    vmovsd (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm1

    mov %rdx, %r8         # B_elem_ptr
    mov %r11, %r9         # E_elem_ptr

    mov (%rsp), %rsi      # vector_count
    test %rsi, %rsi
    jz mult_AB_remainder

mult_AB_vector_loop:
    vmovupd (%r8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r9), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r9)
    add $32, %r8
    add $32, %r9
    dec %rsi
    jnz mult_AB_vector_loop

mult_AB_remainder:
    mov 8(%rsp), %rsi     # remainder_count
    test %rsi, %rsi
    jz mult_AB_end_inner

mult_AB_scalar_loop:
    vmovsd (%r8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%r9), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r9)
    add $8, %r8
    add $8, %r9
    dec %rsi
    jnz mult_AB_scalar_loop

mult_AB_end_inner:
    add $8, %rax
    add 16(%rsp), %rdx
    dec %rdi
    jnz mult_AB_k_loop

mult_AB_next_i:
    add 24(%rsp), %r8
    add 16(%rsp), %r9
    dec %rcx
    jnz mult_AB_i_loop

after_mult_AB:
    add $32, %rsp

    # ============================================================
    # Second multiplication: F = C * D
    # ============================================================

    mov 72(%rsp), %r14    # F_base (overwrite nk)

    # Zero F (nj x nl)
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r14, %r8
    mov %r13, %rcx
    test %rcx, %rcx
    jz 2f
zero_F_i_loop:
    mov %r8, %r9
    mov %r15, %rax
    mov %rax, %r10
    shr $2, %rax
    test %rax, %rax
    jz zero_F_remainder
zero_F_vec_loop:
    vmovupd %ymm0, (%r9)
    add $32, %r9
    dec %rax
    jnz zero_F_vec_loop
zero_F_remainder:
    mov %r10, %rax
    and $3, %rax
    test %rax, %rax
    jz zero_F_next_row
    vxorpd %xmm1, %xmm1, %xmm1
zero_F_scalar_loop:
    vmovsd %xmm1, (%r9)
    add $8, %r9
    dec %rax
    jnz zero_F_scalar_loop
zero_F_next_row:
    mov %r15, %rax
    shl $3, %rax
    add %rax, %r8
    dec %rcx
    jnz zero_F_i_loop
2:

    # Multiply F = C * D
    mov 80(%rsp), %rdi    # C_base
    mov 88(%rsp), %r10    # D_base

    mov %rbx, %rax        # nm
    shl $3, %rax
    mov %rax, %r11        # C_row_stride
    mov %r15, %rax        # nl
    shl $3, %rax
    mov %rax, %rsi        # D_row_stride

    mov %rdi, %r8         # C_row_ptr
    mov %r14, %r9         # F_row_ptr
    mov %r13, %rcx        # i_counter = nj

    sub $32, %rsp
    mov %r15, %rax
    shr $2, %rax
    mov %rax, (%rsp)
    mov %r15, %rax
    and $3, %rax
    mov %rax, 8(%rsp)

mult_CD_i_loop:
    test %rcx, %rcx
    jz after_mult_CD

    mov %rsi, 16(%rsp)
    mov %r11, 24(%rsp)
    mov %r9, %r11

    mov %r8, %rax
    mov %r10, %rdx
    mov %rbx, %rdi        # k_counter = nm

mult_CD_k_loop:
    test %rdi, %rdi
    jz mult_CD_next_i

    vmovsd (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm1

    mov %rdx, %r8
    mov %r11, %r9

    mov (%rsp), %rsi
    test %rsi, %rsi
    jz mult_CD_remainder

mult_CD_vector_loop:
    vmovupd (%r8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r9), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r9)
    add $32, %r8
    add $32, %r9
    dec %rsi
    jnz mult_CD_vector_loop

mult_CD_remainder:
    mov 8(%rsp), %rsi
    test %rsi, %rsi
    jz mult_CD_end_inner

mult_CD_scalar_loop:
    vmovsd (%r8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%r9), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r9)
    add $8, %r8
    add $8, %r9
    dec %rsi
    jnz mult_CD_scalar_loop

mult_CD_end_inner:
    add $8, %rax
    add 16(%rsp), %rdx
    dec %rdi
    jnz mult_CD_k_loop

mult_CD_next_i:
    add 24(%rsp), %r8
    add 16(%rsp), %r9
    dec %rcx
    jnz mult_CD_i_loop

after_mult_CD:
    add $32, %rsp

    # ============================================================
    # Third multiplication: G = E * F
    # ============================================================

    mov 96(%rsp), %rbx    # G_base (overwrite nm)

    # Zero G (ni x nl)
    vxorpd %ymm0, %ymm0, %ymm0
    mov %rbx, %r8
    mov %r12, %rcx
    test %rcx, %rcx
    jz 3f
zero_G_i_loop:
    mov %r8, %r9
    mov %r15, %rax
    mov %rax, %r10
    shr $2, %rax
    test %rax, %rax
    jz zero_G_remainder
zero_G_vec_loop:
    vmovupd %ymm0, (%r9)
    add $32, %r9
    dec %rax
    jnz zero_G_vec_loop
zero_G_remainder:
    mov %r10, %rax
    and $3, %rax
    test %rax, %rax
    jz zero_G_next_row
    vxorpd %xmm1, %xmm1, %xmm1
zero_G_scalar_loop:
    vmovsd %xmm1, (%r9)
    add $8, %r9
    dec %rax
    jnz zero_G_scalar_loop
zero_G_next_row:
    mov %r15, %rax
    shl $3, %rax
    add %rax, %r8
    dec %rcx
    jnz zero_G_i_loop
3:

    # Multiply G = E * F
    mov %rbp, %rdi        # E_base
    mov %r14, %r10        # F_base

    mov %r13, %rax        # nj
    shl $3, %rax
    mov %rax, %r11        # E_row_stride
    mov %r15, %rax        # nl
    shl $3, %rax
    mov %rax, %rsi        # F_row_stride

    mov %rdi, %r8         # E_row_ptr
    mov %rbx, %r9         # G_row_ptr
    mov %r12, %rcx        # i_counter = ni

    sub $32, %rsp
    mov %r15, %rax
    shr $2, %rax
    mov %rax, (%rsp)
    mov %r15, %rax
    and $3, %rax
    mov %rax, 8(%rsp)

mult_EF_i_loop:
    test %rcx, %rcx
    jz after_mult_EF

    mov %rsi, 16(%rsp)
    mov %r11, 24(%rsp)
    mov %r9, %r11

    mov %r8, %rax
    mov %r10, %rdx
    mov %r13, %rdi        # k_counter = nj

mult_EF_k_loop:
    test %rdi, %rdi
    jz mult_EF_next_i

    vmovsd (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm1

    mov %rdx, %r8
    mov %r11, %r9

    mov (%rsp), %rsi
    test %rsi, %rsi
    jz mult_EF_remainder

mult_EF_vector_loop:
    vmovupd (%r8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r9), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r9)
    add $32, %r8
    add $32, %r9
    dec %rsi
    jnz mult_EF_vector_loop

mult_EF_remainder:
    mov 8(%rsp), %rsi
    test %rsi, %rsi
    jz mult_EF_end_inner

mult_EF_scalar_loop:
    vmovsd (%r8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%r9), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r9)
    add $8, %r8
    add $8, %r9
    dec %rsi
    jnz mult_EF_scalar_loop

mult_EF_end_inner:
    add $8, %rax
    add 16(%rsp), %rdx
    dec %rdi
    jnz mult_EF_k_loop

mult_EF_next_i:
    add 24(%rsp), %r8
    add 16(%rsp), %r9
    dec %rcx
    jnz mult_EF_i_loop

after_mult_EF:
    add $32, %rsp

    # Epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
