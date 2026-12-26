    .text
.globl gemm
.type gemm, @function
gemm:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # ni
    mov %rsi, %r13          # nj
    mov %rdx, %r14          # nk
    movsd %xmm0, %xmm6      # alpha
    movsd %xmm1, %xmm7      # beta
    mov %rcx, %r15          # C
    mov %r8, %rbx           # A
    mov %r9, %r10           # B

    vbroadcastsd %xmm7, %ymm10   # beta broadcast for scaling

    xor %rbp, %rbp          # i = 0
    jmp .L_i_test

.L_i_loop:
    # C_row = C + i*nj
    mov %rbp, %rax
    imul %r13, %rax
    lea (%r15,%rax,8), %r11

    # A_row = A + i*nk
    mov %rbp, %rax
    imul %r14, %rax
    lea (%rbx,%rax,8), %rcx

    # --- Scale C_row by beta ---
    xor %rsi, %rsi          # j = 0
.L_scale_vec_cond:
    lea 4(%rsi), %rax
    cmp %r13, %rax
    jg .L_scale_rem_cond
    vmovupd (%r11,%rsi,8), %ymm0
    vmulpd %ymm10, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rsi,8)
    add $4, %rsi
    jmp .L_scale_vec_cond
.L_scale_rem_cond:
    cmp %r13, %rsi
    jge .L_scale_done
.L_scale_rem_loop:
    movsd (%r11,%rsi,8), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r11,%rsi,8)
    inc %rsi
    cmp %r13, %rsi
    jl .L_scale_rem_loop
.L_scale_done:

    # --- Loop over k ---
    xor %r8, %r8            # k = 0
    jmp .L_k_test

.L_k_loop:
    # scalar = alpha * A_row[k]
    movsd (%rcx,%r8,8), %xmm0
    mulsd %xmm6, %xmm0
    vbroadcastsd %xmm0, %ymm1

    # B_row = B + k*nj
    mov %r13, %rax
    imul %r8, %rax
    lea (%r10,%rax,8), %rdx

    # --- Update C_row[j] += scalar * B_row[j] ---
    xor %rsi, %rsi          # j = 0
.L_update_vec_cond:
    lea 4(%rsi), %rax
    cmp %r13, %rax
    jg .L_update_rem_cond
    vmovupd (%r11,%rsi,8), %ymm0   # C
    vmovupd (%rdx,%rsi,8), %ymm2   # B
    vmulpd %ymm1, %ymm2, %ymm2     # scalar * B
    vaddpd %ymm2, %ymm0, %ymm0     # C + product
    vmovupd %ymm0, (%r11,%rsi,8)
    add $4, %rsi
    jmp .L_update_vec_cond
.L_update_rem_cond:
    cmp %r13, %rsi
    jge .L_update_done
.L_update_rem_loop:
    movsd (%r11,%rsi,8), %xmm0   # C
    movsd (%rdx,%rsi,8), %xmm2   # B
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r11,%rsi,8)
    inc %rsi
    cmp %r13, %rsi
    jl .L_update_rem_loop
.L_update_done:

    inc %r8
    jmp .L_k_test
.L_k_test:
    cmp %r14, %r8
    jl .L_k_loop

    inc %rbp
    jmp .L_i_test
.L_i_test:
    cmp %r12, %rbp
    jl .L_i_loop

    # --- Epilogue ---
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size gemm, .-gemm
