.section .text
.global mm2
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

    # Allocate stack space for base pointers (5*8=40), sizes (4*8=32), strides (5*8=40) = 112 bytes, aligned to 16
    sub     $112, %rsp

    # Save base pointers to stack
    mov     %r8,   (%rsp)        # tmp_base
    mov     %r9,   8(%rsp)       # A_base
    mov     16(%rbp), %rax
    mov     %rax, 16(%rsp)       # B_base
    mov     24(%rbp), %rax
    mov     %rax, 24(%rsp)       # C_base
    mov     32(%rbp), %rax
    mov     %rax, 32(%rsp)       # D_base

    # Save sizes to stack
    mov     %rdi, 40(%rsp)       # ni
    mov     %rsi, 48(%rsp)       # nj
    mov     %rdx, 56(%rsp)       # nk
    mov     %rcx, 64(%rsp)       # nl

    # Compute strides (element size = 8)
    mov     %rsi, %rax           # nj
    shl     $3, %rax
    mov     %rax, 72(%rsp)       # stride_nj (nj*8)
    mov     %rdx, %rax           # nk
    shl     $3, %rax
    mov     %rax, 80(%rsp)       # stride_nk (nk*8)
    mov     %rcx, %rax           # nl
    shl     $3, %rax
    mov     %rax, 88(%rsp)       # stride_nl (nl*8)
    # stride_tmp = stride_nj, stride_A = stride_nk, stride_B = stride_nj, stride_C = stride_nl, stride_D = stride_nl

    # Load base pointers into callee-saved registers for fast access
    mov     (%rsp), %r13         # tmp_base -> r13
    mov     8(%rsp), %r14        # A_base   -> r14
    mov     16(%rsp), %r15       # B_base   -> r15
    mov     24(%rsp), %r12       # C_base   -> r12
    mov     32(%rsp), %rbx       # D_base   -> rbx

    # Load sizes into volatile registers
    mov     40(%rsp), %r8        # ni
    mov     48(%rsp), %r9        # nj
    mov     56(%rsp), %r10       # nk
    mov     64(%rsp), %r11       # nl

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm0    # ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1    # ymm1 = beta

    # ---------------------------------------------------------------------
    # Step 1: tmp = alpha * A * B   (tmp: ni x nj, A: ni x nk, B: nk x nj)
    # ---------------------------------------------------------------------
    mov     %r13, %rdi           # tmp_row = tmp_base
    mov     %r14, %rsi           # A_row   = A_base
    test    %r8, %r8
    jz      .step1_done

.i_loop1:
    # Zero tmp_row (length nj)
    vxorpd  %ymm4, %ymm4, %ymm4
    xor     %rax, %rax
.zero_vec_loop1:
    cmp     %r9, %rax
    jge     .zero_scalar_loop1
    lea     4(%rax), %rcx
    cmp     %r9, %rcx
    ja      .zero_scalar_loop1
    vmovupd %ymm4, (%rdi,%rax,8)
    add     $4, %rax
    jmp     .zero_vec_loop1
.zero_scalar_loop1:
    cmp     %r9, %rax
    jge     .zero_done1
    vxorpd  %xmm4, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi,%rax,8)
    inc     %rax
    jmp     .zero_scalar_loop1
.zero_done1:

    # k-loop over nk
    mov     %r15, %rdx           # B_row = B_base
    xor     %rcx, %rcx           # k = 0
.k_loop1:
    cmp     %r10, %rcx
    jge     .k_loop1_done

    # Load a = A_row[k], multiply by alpha, broadcast to YMM5
    vmovsd  (%rsi,%rcx,8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5     # xmm0 = alpha (low 64 bits of ymm0)
    vbroadcastsd %xmm5, %ymm5       # ymm5 = a_alpha

    # j-loop vectorized
    xor     %rax, %rax
.j_vec_loop1:
    cmp     %r9, %rax
    jge     .j_scalar_loop1
    lea     4(%rax), %r11
    cmp     %r9, %r11
    ja      .j_scalar_loop1
    vmovupd (%rdx,%rax,8), %ymm6    # B vector
    vmovupd (%rdi,%rax,8), %ymm7    # tmp vector
    vfmadd231pd %ymm5, %ymm6, %ymm7 # tmp += a_alpha * B
    vmovupd %ymm7, (%rdi,%rax,8)
    add     $4, %rax
    jmp     .j_vec_loop1
.j_scalar_loop1:
    cmp     %r9, %rax
    jge     .j_done1
    vmovsd  (%rdx,%rax,8), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  (%rdi,%rax,8), %xmm6, %xmm7
    vmovsd  %xmm7, (%rdi,%rax,8)
    inc     %rax
    jmp     .j_scalar_loop1
.j_done1:

    inc     %rcx
    add     72(%rsp), %rdx          # B_row += stride_nj (nj*8)
    jmp     .k_loop1
.k_loop1_done:

    # Next i
    add     72(%rsp), %rdi          # tmp_row += stride_nj (nj*8)
    add     80(%rsp), %rsi          # A_row   += stride_nk (nk*8)
    dec     %r8
    jnz     .i_loop1
.step1_done:

    # ---------------------------------------------------------------------
    # Step 2: D = tmp * C + beta * D   (D: ni x nl, tmp: ni x nj, C: nj x nl)
    # ---------------------------------------------------------------------
    # Reload sizes
    mov     40(%rsp), %r8           # ni
    mov     48(%rsp), %r9           # nj
    mov     64(%rsp), %r11          # nl

    mov     %r13, %rdi              # tmp_row = tmp_base
    mov     %rbx, %rsi              # D_row   = D_base
    test    %r8, %r8
    jz      .step2_done

.i_loop2:
    # Scale D_row by beta
    xor     %rax, %rax
.scale_vec_loop2:
    cmp     %r11, %rax
    jge     .scale_scalar_loop2
    lea     4(%rax), %rcx
    cmp     %r11, %rcx
    ja      .scale_scalar_loop2
    vmovupd (%rsi,%rax,8), %ymm6
    vmulpd  %ymm1, %ymm6, %ymm6
    vmovupd %ymm6, (%rsi,%rax,8)
    add     $4, %rax
    jmp     .scale_vec_loop2
.scale_scalar_loop2:
    cmp     %r11, %rax
    jge     .scale_done2
    vmovsd  (%rsi,%rax,8), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vmovsd  %xmm6, (%rsi,%rax,8)
    inc     %rax
    jmp     .scale_scalar_loop2
.scale_done2:

    # Accumulate tmp * C
    mov     %r12, %rdx              # C_row = C_base
    xor     %r10, %r10              # j = 0
.j_loop2:
    cmp     %r9, %r10
    jge     .j_loop2_done

    # Broadcast tmp_row[j] to YMM7
    vmovsd  (%rdi,%r10,8), %xmm7
    vbroadcastsd %xmm7, %ymm7

    # l-loop vectorized
    xor     %rcx, %rcx
.l_vec_loop2:
    cmp     %r11, %rcx
    jge     .l_scalar_loop2
    lea     4(%rcx), %rax
    cmp     %r11, %rax
    ja      .l_scalar_loop2
    vmovupd (%rdx,%rcx,8), %ymm6    # C vector
    vmovupd (%rsi,%rcx,8), %ymm8    # D vector
    vfmadd231pd %ymm7, %ymm6, %ymm8 # D += t * C
    vmovupd %ymm8, (%rsi,%rcx,8)
    add     $4, %rcx
    jmp     .l_vec_loop2
.l_scalar_loop2:
    cmp     %r11, %rcx
    jge     .l_done2
    vmovsd  (%rdx,%rcx,8), %xmm6
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  (%rsi,%rcx,8), %xmm6, %xmm8
    vmovsd  %xmm8, (%rsi,%rcx,8)
    inc     %rcx
    jmp     .l_scalar_loop2
.l_done2:

    inc     %r10
    add     88(%rsp), %rdx          # C_row += stride_nl (nl*8)
    jmp     .j_loop2
.j_loop2_done:

    # Next i
    add     72(%rsp), %rdi          # tmp_row += stride_nj (nj*8)
    add     88(%rsp), %rsi          # D_row   += stride_nl (nl*8)
    dec     %r8
    jnz     .i_loop2
.step2_done:

    # Epilogue: restore stack and registers
    add     $112, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm2, .-mm2
