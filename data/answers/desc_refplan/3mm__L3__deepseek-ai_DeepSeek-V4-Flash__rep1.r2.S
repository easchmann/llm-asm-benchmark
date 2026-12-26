    .text
    .globl mm3
    .type mm3, @function

# System V calling convention:
# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# Stack (at entry, before pushes): [rsp]=ret, [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # align stack to 16 bytes (6*8=48, +8=56 total)

    # Now stack args are at:
    # 56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G

    # Save original parameters
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl
    movq    %r8, %rbx         # nm
    movq    %r9, %rbp         # E

    # ============================================
    # Product 1: E = A * B
    # E is ni x nj, A is ni x nk, B is nk x nj
    # r12=ni, r14=nk, r13=nj, rbp=E, A at 56, B at 64

    # Zero E
    movq    %r12, %rax        # p = ni
    movq    %rbp, %rcx        # X = E
    xorl    %edx, %edx        # i = 0
zero_E_outer:
    cmpq    %rax, %rdx
    jge     zero_E_done
    xorl    %esi, %esi        # j = 0
zero_E_inner:
    cmpq    %r13, %rsi
    jge     zero_E_next
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rsi,8)
    addq    $4, %rsi
    cmpq    %r13, %rsi
    jg      zero_E_tail
    jmp     zero_E_inner
zero_E_tail:
    subq    $4, %rsi
    cmpq    %r13, %rsi
    jge     zero_E_next
zero_E_tail_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rsi,8)
    incq    %rsi
    cmpq    %r13, %rsi
    jl      zero_E_tail_loop
zero_E_next:
    addq    %r13, %rcx        # advance row
    incq    %rdx
    jmp     zero_E_outer
zero_E_done:

    # Main product loop for E = A*B
    movq    %rbp, %rcx        # X = E
    xorl    %r8d, %r8d        # i = 0
E_row_loop:
    cmpq    %r12, %r8
    jge     E_row_done

    xorl    %r9d, %r9d        # k = 0
E_k_loop:
    cmpq    %r14, %r9
    jge     E_k_done

    # Broadcast A[i][k]
    movq    %r9, %r10
    imulq   %r14, %r8, %r11   # i*nk
    addq    %r10, %r11
    movq    56(%rsp), %rax    # A
    vbroadcastsd (%rax,%r11,8), %ymm0

    # Z_row = B + k*nj
    movq    64(%rsp), %rax    # B
    movq    %r9, %r11
    imulq   %r13, %r11
    leaq    (%rax,%r11,8), %r11

    # Vector part
    movq    %r13, %rsi
    andq    $-4, %rsi
    xorl    %edi, %edi        # j = 0
E_vec_loop:
    cmpq    %rsi, %rdi
    jge     E_vec_done
    vmovupd (%rcx,%rdi,8), %ymm1
    vmovupd (%r11,%rdi,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%rcx,%rdi,8)
    addq    $4, %rdi
    jmp     E_vec_loop
E_vec_done:

    # Scalar tail
E_scalar_loop:
    cmpq    %r13, %rdi
    jge     E_scalar_done
    vmovsd  (%rcx,%rdi,8), %xmm1
    vmovsd  (%r11,%rdi,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  %xmm1, (%rcx,%rdi,8)
    incq    %rdi
    jmp     E_scalar_loop
E_scalar_done:

    incq    %r9
    jmp     E_k_loop
E_k_done:

    addq    %r13, %rcx        # advance X row
    incq    %r8
    jmp     E_row_loop
E_row_done:

    # ============================================
    # Product 2: F = C * D
    # F is nj x nl, C is nj x nm, D is nm x nl
    # r13=nj, r15=nl, rbx=nm, F at 72, C at 80, D at 88

    # Zero F
    movq    %r13, %rax        # p = nj
    movq    72(%rsp), %rcx    # X = F
    xorl    %edx, %edx        # i = 0
zero_F_outer:
    cmpq    %rax, %rdx
    jge     zero_F_done
    xorl    %esi, %esi        # j = 0
zero_F_inner:
    cmpq    %r15, %rsi
    jge     zero_F_next
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rsi,8)
    addq    $4, %rsi
    cmpq    %r15, %rsi
    jg      zero_F_tail
    jmp     zero_F_inner
zero_F_tail:
    subq    $4, %rsi
    cmpq    %r15, %rsi
    jge     zero_F_next
zero_F_tail_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rsi,8)
    incq    %rsi
    cmpq    %r15, %rsi
    jl      zero_F_tail_loop
zero_F_next:
    addq    %r15, %rcx        # advance row
    incq    %rdx
    jmp     zero_F_outer
zero_F_done:

    # Main product loop for F = C*D
    movq    72(%rsp), %rcx    # X = F
    xorl    %r8d, %r8d        # i = 0
F_row_loop:
    cmpq    %r13, %r8
    jge     F_row_done

    xorl    %r9d, %r9d        # k = 0
F_k_loop:
    cmpq    %rbx, %r9
    jge     F_k_done

    # Broadcast C[i][k]
    movq    %r9, %r10
    imulq   %rbx, %r8, %r11   # i*nm
    addq    %r10, %r11
    movq    80(%rsp), %rax    # C
    vbroadcastsd (%rax,%r11,8), %ymm0

    # Z_row = D + k*nl
    movq    88(%rsp), %rax    # D
    movq    %r9, %r11
    imulq   %r15, %r11
    leaq    (%rax,%r11,8), %r11

    # Vector part
    movq    %r15, %rsi
    andq    $-4, %rsi
    xorl    %edi, %edi        # j = 0
F_vec_loop:
    cmpq    %rsi, %rdi
    jge     F_vec_done
    vmovupd (%rcx,%rdi,8), %ymm1
    vmovupd (%r11,%rdi,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%rcx,%rdi,8)
    addq    $4, %rdi
    jmp     F_vec_loop
F_vec_done:

    # Scalar tail
F_scalar_loop:
    cmpq    %r15, %rdi
    jge     F_scalar_done
    vmovsd  (%rcx,%rdi,8), %xmm1
    vmovsd  (%r11,%rdi,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  %xmm1, (%rcx,%rdi,8)
    incq    %rdi
    jmp     F_scalar_loop
F_scalar_done:

    incq    %r9
    jmp     F_k_loop
F_k_done:

    addq    %r15, %rcx        # advance X row
    incq    %r8
    jmp     F_row_loop
F_row_done:

    # ============================================
    # Product 3: G = E * F
    # G is ni x nl, E is ni x nj, F is nj x nl
    # r12=ni, r15=nl, r13=nj, rbp=E, F at 72, G at 96

    # Zero G
    movq    %r12, %rax        # p = ni
    movq    96(%rsp), %rcx    # X = G
    xorl    %edx, %edx        # i = 0
zero_G_outer:
    cmpq    %rax, %rdx
    jge     zero_G_done
    xorl    %esi, %esi        # j = 0
zero_G_inner:
    cmpq    %r15, %rsi
    jge     zero_G_next
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rsi,8)
    addq    $4, %rsi
    cmpq    %r15, %rsi
    jg      zero_G_tail
    jmp     zero_G_inner
zero_G_tail:
    subq    $4, %rsi
    cmpq    %r15, %rsi
    jge     zero_G_next
zero_G_tail_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rsi,8)
    incq    %rsi
    cmpq    %r15, %rsi
    jl      zero_G_tail_loop
zero_G_next:
    addq    %r15, %rcx        # advance row
    incq    %rdx
    jmp     zero_G_outer
zero_G_done:

    # Main product loop for G = E*F
    movq    96(%rsp), %rcx    # X = G
    xorl    %r8d, %r8d        # i = 0
G_row_loop:
    cmpq    %r12, %r8
    jge     G_row_done

    xorl    %r9d, %r9d        # k = 0
G_k_loop:
    cmpq    %r13, %r9
    jge     G_k_done

    # Broadcast E[i][k]
    movq    %r9, %r10
    imulq   %r13, %r8, %r11   # i*nj
    addq    %r10, %r11
    movq    %rbp, %rax        # E
    vbroadcastsd (%rax,%r11,8), %ymm0

    # Z_row = F + k*nl
    movq    72(%rsp), %rax    # F
    movq    %r9, %r11
    imulq   %r15, %r11
    leaq    (%rax,%r11,8), %r11

    # Vector part
    movq    %r15, %rsi
    andq    $-4, %rsi
    xorl    %edi, %edi        # j = 0
G_vec_loop:
    cmpq    %rsi, %rdi
    jge     G_vec_done
    vmovupd (%rcx,%rdi,8), %ymm1
    vmovupd (%r11,%rdi,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%rcx,%rdi,8)
    addq    $4, %rdi
    jmp     G_vec_loop
G_vec_done:

    # Scalar tail
G_scalar_loop:
    cmpq    %r15, %rdi
    jge     G_scalar_done
    vmovsd  (%rcx,%rdi,8), %xmm1
    vmovsd  (%r11,%rdi,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  %xmm1, (%rcx,%rdi,8)
    incq    %rdi
    jmp     G_scalar_loop
G_scalar_done:

    incq    %r9
    jmp     G_k_loop
G_k_done:

    addq    %r15, %rcx        # advance X row
    incq    %r8
    jmp     G_row_loop
G_row_done:

    # Cleanup and return
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
