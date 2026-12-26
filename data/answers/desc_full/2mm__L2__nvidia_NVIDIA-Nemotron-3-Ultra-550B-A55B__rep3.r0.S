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

    # Save base pointers into callee-saved registers
    mov     %r8,  %r15          # tmp_base  -> r15
    mov     %r9,  %r14          # A_base    -> r14
    mov     16(%rbp), %r13      # B_base    -> r13
    mov     24(%rbp), %r12      # C_base    -> r12
    mov     32(%rbp), %rbx      # D_base    -> rbx

    # Sizes into volatile registers
    mov     %rdi, %r8           # ni
    mov     %rsi, %r9           # nj
    mov     %rdx, %r10          # nk
    mov     %rcx, %r11          # nl

    # Broadcast alpha to YMM0 (alpha in xmm0)
    vbroadcastsd %xmm0, %ymm0

    # Allocate stack space for sizes and strides (64 bytes, 16-byte aligned)
    sub     $64, %rsp
    mov     %r8,   (%rsp)       # ni
    mov     %r9,   8(%rsp)      # nj
    mov     %r10, 16(%rsp)      # nk
    mov     %r11, 24(%rsp)      # nl

    # Compute strides (nj*8, nk*8, nl*8)
    mov     %r9, %rax
    shl     $3, %rax
    mov     %rax, 32(%rsp)      # stride_nj
    mov     %r10, %rax
    shl     $3, %rax
    mov     %rax, 40(%rsp)      # stride_nk
    mov     %r11, %rax
    shl     $3, %rax
    mov     %rax, 48(%rsp)      # stride_nl

    # ---------------------------------------------------------------------
    # Step 1: tmp = alpha * A * B   (tmp: ni x nj, A: ni x nk, B: nk x nj)
    # ---------------------------------------------------------------------
    mov     %r15, %rdi          # tmp_row = tmp_base
    mov     %r14, %rsi          # A_row   = A_base
    # r8 = ni, r9 = nj, r10 = nk
    test    %r8, %r8
    jz      .step1_done

.i_loop1:
    # Zero tmp_row (length nj)
    vxorpd  %ymm4, %ymm4, %ymm4
    xor     %rax, %rax
.zero_vec_loop1:
    cmp     %r9, %rax
    jge     .zero_scalar_loop1
    lea     4(%rax), %r11
    cmp     %r9, %r11
    ja      .zero_scalar_loop1
    vmovupd %ymm4, (%rdi,%rax,8)
    add     $4, %rax
    jmp     .zero_vec_loop1
.zero_scalar_loop1:
    cmp     %r9, %rax
    jge     .zero_done1
    movq    $0, (%rdi,%rax,8)
    inc     %rax
    jmp     .zero_scalar_loop1
.zero_done1:

    # k-loop over nk
    mov     %r13, %rdx          # B_row = B_base
    xor     %rcx, %rcx          # k = 0
.k_loop1:
    cmp     %r10, %rcx
    jge     .k_loop1_done

    # Load a = A_row[k], multiply by alpha, broadcast to YMM1
    vmovsd  (%rsi,%rcx,8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5     # xmm0 = alpha (low 64 bits of ymm0)
    vbroadcastsd %xmm5, %ymm1       # ymm1 = a_alpha

    # j-loop vectorized
    xor     %rax, %rax
.j_vec_loop1:
    cmp     %r9, %rax
    jge     .j_scalar_loop1
    lea     4(%rax), %r11
    cmp     %r9, %r11
    ja      .j_scalar_loop1
    vmovupd (%rdx,%rax,8), %ymm2    # B vector
    vmovupd (%rdi,%rax,8), %ymm3    # tmp vector
    vfmadd231pd %ymm1, %ymm2, %ymm3 # tmp += a_alpha * B
    vmovupd %ymm3, (%rdi,%rax,8)
    add     $4, %rax
    jmp     .j_vec_loop1
.j_scalar_loop1:
    cmp     %r9, %rax
    jge     .j_done1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm5, %xmm2, %xmm2
    vaddsd  (%rdi,%rax,8), %xmm2, %xmm3
    vmovsd  %xmm3, (%rdi,%rax,8)
    inc     %rax
    jmp     .j_scalar_loop1
.j_done1:

    inc     %rcx
    add     32(%rsp), %rdx          # B_row += stride_nj
    jmp     .k_loop1
.k_loop1_done:

    # Next i
    add     40(%rsp), %rdi          # tmp_row += stride_nk
    add     40(%rsp), %rsi          # A_row   += stride_nk
    dec     %r8
    jnz     .i_loop1
.step1_done:

    # ---------------------------------------------------------------------
    # Step 2: D = tmp * C + beta * D   (D: ni x nl, tmp: ni x nj, C: nj x nl)
    # ---------------------------------------------------------------------
    # Reload sizes and strides
    mov     (%rsp), %r8             # ni
    mov     8(%rsp), %r9            # nj
    mov     24(%rsp), %r11          # nl

    # Broadcast beta to YMM5 (beta in xmm1)
    vbroadcastsd %xmm1, %ymm5

    mov     %r15, %rdi              # tmp_row = tmp_base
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
    vmulpd  %ymm5, %ymm6, %ymm6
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
    add     32(%rsp), %rdx          # C_row += stride_nj
    jmp     .j_loop2
.j_loop2_done:

    # Next i
    add     40(%rsp), %rdi          # tmp_row += stride_nk
    add     48(%rsp), %rsi          # D_row   += stride_nl
    dec     %r8
    jnz     .i_loop2
.step2_done:

    # Epilogue: restore stack and registers
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm2, .-mm2
