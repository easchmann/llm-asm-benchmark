.section .text
.global mm2
.type mm2, @function
mm2:
    .cfi_startproc
    # Save callee-saved registers
    push    %rbp
    .cfi_def_cfa_offset 16
    .cfi_offset %rbp, -16
    push    %rbx
    .cfi_def_cfa_offset 24
    .cfi_offset %rbx, -24
    push    %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    push    %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    push    %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    push    %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    # Move integer arguments to callee-saved registers
    mov     %rdi, %r13            # ni
    mov     %rsi, %r14            # nj
    mov     %rdx, %r15            # nk
    mov     %rcx, %rbx            # nl

    # tmp in %r8, A in %r9
    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm0    # ymm0 = alpha
    vbroadcastsd  %xmm1, %ymm1    # ymm1 = beta

    # ============================================================
    # Zero tmp (ni x nj)
    # ============================================================
    mov     %r8, %rdi             # tmp_row = tmp
    xor     %rax, %rax            # i = 0
    mov     %r14, %rbp
    and     $-4, %rbp             # rbp = nj_vec (multiple of 4)
    vxorpd  %ymm2, %ymm2, %ymm2   # zero vector
.zero_i_loop:
    mov     %rdi, %rsi            # tmp_ptr = tmp_row
    xor     %rcx, %rcx            # j = 0
.zero_j_vec_loop:
    vmovupd %ymm2, (%rsi, %rcx, 8)
    add     $4, %rcx
    cmp     %rbp, %rcx
    jl      .zero_j_vec_loop
    # remainder
    cmp     %r14, %rcx
    je      .zero_i_next
.zero_j_rem_loop:
    movq    $0, (%rsi, %rcx, 8)
    inc     %rcx
    cmp     %r14, %rcx
    jne     .zero_j_rem_loop
.zero_i_next:
    inc     %rax
    lea     (%rdi, %r14, 8), %rdi     # tmp_row += nj*8
    cmp     %r13, %rax
    jl      .zero_i_loop

    # ============================================================
    # Load stack arguments: B, C, D
    # ============================================================
    mov     56(%rsp), %r10        # B
    mov     64(%rsp), %r11        # C
    mov     72(%rsp), %r12        # D

    # ============================================================
    # Compute tmp = alpha * A * B
    # ============================================================
    mov     %r9, %rsi             # A_row = A
    mov     %r8, %rdi             # tmp_row = tmp
    xor     %rax, %rax            # i = 0
.loop_i:
    xor     %rcx, %rcx            # k = 0
    mov     %r10, %r9             # B_row = B (r9 free after A moved to rsi)
.loop_k:
    # load A[i][k]
    vmovsd  (%rsi, %rcx, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3   # ymm3 = alpha * A[i][k]
    # vector loop over j
    xor     %rdx, %rdx            # j = 0
.loop_j_vec:
    vmovupd (%r9, %rdx, 8), %ymm4     # B[k][j]
    vmovupd (%rdi, %rdx, 8), %ymm5    # tmp[i][j]
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi, %rdx, 8)
    add     $4, %rdx
    cmp     %rbp, %rdx              # rbp holds nj_vec
    jne     .loop_j_vec
    # remainder
    cmp     %r14, %rdx
    je      .k_next
.loop_j_rem:
    vmovsd  (%r9, %rdx, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdi, %rdx, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi, %rdx, 8)
    inc     %rdx
    cmp     %r14, %rdx
    jne     .loop_j_rem
.k_next:
    inc     %rcx
    lea     (%r9, %r14, 8), %r9         # B_row += nj*8
    cmp     %r15, %rcx
    jl      .loop_k
    # next i
    inc     %rax
    lea     (%rdi, %r14, 8), %rdi       # tmp_row += nj*8
    lea     (%rsi, %r15, 8), %rsi       # A_row += nk*8
    cmp     %r13, %rax
    jl      .loop_i

    # ============================================================
    # Scale D by beta (D = beta * D)
    # ============================================================
    mov     %r12, %rdi            # D_row = D
    xor     %rax, %rax            # i = 0
    mov     %rbx, %rbp
    and     $-4, %rbp             # rbp = nl_vec
.scale_i_loop:
    mov     %rdi, %rsi            # D_ptr
    xor     %rcx, %rcx            # l = 0
.scale_l_vec_loop:
    vmovupd (%rsi, %rcx, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi, %rcx, 8)
    add     $4, %rcx
    cmp     %rbp, %rcx
    jne     .scale_l_vec_loop
    cmp     %rbx, %rcx
    je      .scale_i_next
.scale_l_rem_loop:
    vmovsd  (%rsi, %rcx, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi, %rcx, 8)
    inc     %rcx
    cmp     %rbx, %rcx
    jne     .scale_l_rem_loop
.scale_i_next:
    inc     %rax
    lea     (%rdi, %rbx, 8), %rdi       # D_row += nl*8
    cmp     %r13, %rax
    jl      .scale_i_loop

    # ============================================================
    # Compute D += tmp * C
    # ============================================================
    mov     %r8, %rsi             # tmp_row = tmp
    mov     %r12, %rdi            # D_row = D
    xor     %rax, %rax            # i = 0
    lea     (,%rbx,8), %r9        # r9 = nl*8
.loop_i2:
    mov     %r11, %r10            # C_row = C (use r10 for C_row)
    xor     %rcx, %rcx            # j = 0
.loop_j2:
    vmovsd  (%rsi, %rcx, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    xor     %rdx, %rdx            # l = 0
.loop_l_vec2:
    vmovupd (%r10, %rdx, 8), %ymm4
    vmovupd (%rdi, %rdx, 8), %ymm5
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi, %rdx, 8)
    add     $4, %rdx
    cmp     %rbp, %rdx            # rbp holds nl_vec
    jne     .loop_l_vec2
    cmp     %rbx, %rdx
    je      .l_done
.loop_l_rem2:
    vmovsd  (%r10, %rdx, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdi, %rdx, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi, %rdx, 8)
    inc     %rdx
    cmp     %rbx, %rdx
    jne     .loop_l_rem2
.l_done:
    inc     %rcx
    add     %r9, %r10             # C_row += nl*8
    cmp     %r14, %rcx
    jl      .loop_j2
    # next i
    inc     %rax
    lea     (%rsi, %r14, 8), %rsi     # tmp_row += nj*8
    lea     (%rdi, %rbx, 8), %rdi     # D_row += nl*8
    cmp     %r13, %rax
    jl      .loop_i2

    # Epilogue: restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .cfi_endproc
.size mm2, .-mm2
