.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers and set up frame
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $40, %rsp            # space for 5 strides (8 bytes each)

    # Save stack arguments (B, C, D) - they are at fixed offsets from original RSP
    # After 6 pushes (rbp, rbx, r12, r13, r14, r15), original RSP = RSP + 48
    # 7th arg (B) at original RSP+8 = RSP+56
    # 8th arg (C) at original RSP+16 = RSP+64
    # 9th arg (D) at original RSP+24 = RSP+72
    mov     56(%rsp), %r10       # B
    mov     64(%rsp), %r11       # C
    mov     72(%rsp), %r12       # D

    # Move register arguments to callee-saved registers
    mov     %rdi, %r13           # ni
    mov     %rsi, %r14           # nj
    mov     %rdx, %r15           # nk
    mov     %rcx, %rbx           # nl
    # r8 = tmp (already in r8)
    # r9 = A  (already in r9)

    # Compute strides (in bytes) and store on stack
    mov     %r15, %rax           # nk
    shl     $3, %rax
    mov     %rax, -8(%rbp)       # stride_A = nk*8

    mov     %r14, %rax           # nj
    shl     $3, %rax
    mov     %rax, -16(%rbp)      # stride_B = nj*8
    mov     %rax, -40(%rbp)      # stride_tmp = nj*8

    mov     %rbx, %rax           # nl
    shl     $3, %rax
    mov     %rax, -24(%rbp)      # stride_C = nl*8
    mov     %rax, -32(%rbp)      # stride_D = nl*8

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm2    # alpha
    vbroadcastsd %xmm1, %ymm3    # beta

    # -----------------------------------------------------------------
    # Kernel 1: tmp = alpha * A * B
    # Step 1: Zero tmp (ni x nj)
    # -----------------------------------------------------------------
    mov     %r8, %rdi            # tmp_base
    mov     %r13, %rcx           # ni
    test    %rcx, %rcx
    jz      1f
    vxorpd  %ymm0, %ymm0, %ymm0  # zero vector
.zero_row_loop:
    mov     %rdi, %rsi           # current element pointer
    mov     %r14, %rax           # nj
.zero_vec_loop:
    cmp     $4, %rax
    jl      .zero_scalar_loop
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    sub     $4, %rax
    jmp     .zero_vec_loop
.zero_scalar_loop:
    test    %rax, %rax
    jz      .zero_next_row
    movq    $0, (%rsi)
    add     $8, %rsi
    dec     %rax
    jmp     .zero_scalar_loop
.zero_next_row:
    add     -40(%rbp), %rdi      # stride_tmp
    dec     %rcx
    jnz     .zero_row_loop
1:

    # Step 2: Accumulate tmp += A * B (without alpha yet)
    # r9 = A_base, r10 = B_base, r8 = tmp_base
    # strides: stride_A = -8(%rbp), stride_B = -16(%rbp), stride_tmp = -40(%rbp)
    mov     %r9, %rdx            # A_row = A_base
    mov     %r8, %rdi            # tmp_row = tmp_base
    mov     %r13, %rcx           # i counter = ni
    test    %rcx, %rcx
    jz      .after_accum
.i_loop:
    mov     %r10, %rsi           # B_row = B_base
    mov     %r15, %rax           # k counter = nk
    test    %rax, %rax
    jz      .next_i
.k_loop:
    vmovsd  (%rdx), %xmm0        # load a = A_row[k]
    vbroadcastsd %xmm0, %ymm0    # broadcast a
    mov     %r14, %rbx           # j counter = nj
    mov     %rsi, %r11           # B_ptr = B_row
    mov     %rdi, %r12           # tmp_ptr = tmp_row
.j_vec_loop:
    cmp     $4, %rbx
    jl      .j_scalar_loop
    vmovupd (%r11), %ymm1        # load B_vec
    vmovupd (%r12), %ymm2        # load tmp_vec
    vmulpd  %ymm0, %ymm1, %ymm4  # a * B_vec
    vaddpd  %ymm4, %ymm2, %ymm2  # tmp_vec + a*B_vec
    vmovupd %ymm2, (%r12)        # store tmp_vec
    add     $32, %r11
    add     $32, %r12
    sub     $4, %rbx
    jmp     .j_vec_loop
.j_scalar_loop:
    test    %rbx, %rbx
    jz      .end_j_loop
    movsd   (%r11), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r12), %xmm1
    movsd   %xmm1, (%r12)
    add     $8, %r11
    add     $8, %r12
    dec     %rbx
    jmp     .j_scalar_loop
.end_j_loop:
    add     $8, %rdx             # A_row next k
    add     -16(%rbp), %rsi      # B_row += stride_B
    dec     %rax
    jnz     .k_loop
.next_i:
    add     -8(%rbp), %rdx       # A_row += stride_A
    add     -40(%rbp), %rdi      # tmp_row += stride_tmp
    dec     %rcx
    jnz     .i_loop
.after_accum:

    # Step 3: Scale tmp by alpha
    mov     %r8, %rdi            # tmp_base
    mov     %r13, %rcx           # ni
    test    %rcx, %rcx
    jz      .after_scale
.scale_row_loop:
    mov     %rdi, %rsi
    mov     %r14, %rax           # nj
.scale_vec_loop:
    cmp     $4, %rax
    jl      .scale_scalar_loop
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0  # * alpha
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    sub     $4, %rax
    jmp     .scale_vec_loop
.scale_scalar_loop:
    test    %rax, %rax
    jz      .scale_next_row
    movsd   (%rsi), %xmm0
    mulsd   %xmm2, %xmm0         # * alpha (low 64 bits of ymm2)
    movsd   %xmm0, (%rsi)
    add     $8, %rsi
    dec     %rax
    jmp     .scale_scalar_loop
.scale_next_row:
    add     -40(%rbp), %rdi      # stride_tmp
    dec     %rcx
    jnz     .scale_row_loop
.after_scale:

    # -----------------------------------------------------------------
    # Kernel 2: D = tmp * C + beta * D
    # Reload C_base and D_base from stack (r11, r12 were clobbered)
    # -----------------------------------------------------------------
    mov     64(%rsp), %r11       # C_base
    mov     72(%rsp), %r12       # D_base
    mov     %r11, %r9            # save C_base in r9 (free volatile)
    # r8 = tmp_base, r12 = D_base, r9 = C_base
    # strides: stride_tmp = -40(%rbp), stride_C = -24(%rbp), stride_D = -32(%rbp)
    mov     %r8, %rdx            # tmp_row = tmp_base
    mov     %r12, %rdi           # D_row = D_base
    mov     %r13, %rcx           # i counter = ni
    test    %rcx, %rcx
    jz      .after_kernel2
.i2_loop:
    mov     %r14, %rax           # k counter = nj
    test    %rax, %rax
    jz      .next_i2
    mov     %r9, %rsi            # C_row = C_base
.k2_loop:
    vmovsd  (%rdx), %xmm0        # load t = tmp_row[k]
    vbroadcastsd %xmm0, %ymm0    # broadcast t
    mov     %rbx, %r15           # j counter = nl
    mov     %rsi, %r10           # C_ptr = C_row
    mov     %rdi, %r11           # D_ptr = D_row
.j2_vec_loop:
    cmp     $4, %r15
    jl      .j2_scalar_loop
    vmovupd (%r10), %ymm1        # load C_vec
    vmovupd (%r11), %ymm2        # load D_vec
    vmulpd  %ymm3, %ymm2, %ymm2  # beta * D_vec
    vmulpd  %ymm0, %ymm1, %ymm4  # t * C_vec
    vaddpd  %ymm4, %ymm2, %ymm2  # beta*D + t*C
    vmovupd %ymm2, (%r11)        # store D_vec
    add     $32, %r10
    add     $32, %r11
    sub     $4, %r15
    jmp     .j2_vec_loop
.j2_scalar_loop:
    test    %r15, %r15
    jz      .end_j2_loop
    movsd   (%r10), %xmm1
    movsd   (%r11), %xmm2
    mulsd   %xmm3, %xmm2         # beta * D
    mulsd   %xmm0, %xmm1         # t * C
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r11)
    add     $8, %r10
    add     $8, %r11
    dec     %r15
    jmp     .j2_scalar_loop
.end_j2_loop:
    add     $8, %rdx             # tmp_row next k
    add     -24(%rbp), %rsi      # C_row += stride_C
    dec     %rax
    jnz     .k2_loop
.next_i2:
    add     -40(%rbp), %rdx      # tmp_row += stride_tmp
    add     -32(%rbp), %rdi      # D_row += stride_D
    dec     %rcx
    jnz     .i2_loop
.after_kernel2:

    # Epilogue: restore registers and return
    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm2, .-mm2
