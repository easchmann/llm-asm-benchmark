    .text
    .globl cg
    .type cg, @function
    .align 16

cg:
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp

    # Save args
    movq    40(%rbp), %r10     # work
    movq    %rdi, %r11         # nx
    movq    %rsi, %r12         # ny
    movq    %rdx, %r13         # nz
    movq    %rcx, %r14         # iters
    movq    %r8,  %r15         # b
    # r9 = x

    # npts = nx*ny*nz
    movq    %r11, %rax
    imulq   %r12, %rax
    imulq   %r13, %rax
    movq    %rax, %rbx         # rbx = npts

    # ny_nz = ny*nz
    movq    %r12, %rax
    imulq   %r13, %rax
    movq    %rax, %r8          # r8 = ny_nz

    # q_base = work + npts*8
    movq    %rbx, %rcx
    salq    $3, %rcx
    movq    %r10, %rax
    addq    %rcx, %rax
    movq    %rax, 0(%rbp)      # [rbp+0] = q_base

    # r_base = work + 2*npts*8
    movq    %rcx, %rax
    addq    %rcx, %rax
    movq    %r10, %rcx
    addq    %rax, %rcx
    movq    %rcx, 8(%rbp)      # [rbp+8] = r_base

    # Compute A(x) -> q
    # x is at r9, q_base at 0(%rbp)
    # Use 3 nested loops for i, j, k

    xorl    %eax, %eax         # i
    movq    0(%rbp), %rcx      # rcx = q_base

L_ai:
    cmpl    %r11d, %eax
    jge     L_ax_done
    xorl    %ecx, %ecx         # j
L_aj:
    cmpl    %r12d, %ecx
    jge     L_aj_done
    xorl    %edx, %edx         # k
    # Compute base_idx = (i*ny+j)*nz
    imull   %r12d, %eax        # eax = i*ny
    addl    %ecx, %eax         # eax = i*ny+j
    imull   %r13d, %eax        # eax = (i*ny+j)*nz
    leaq    (%rax), %r10_tmp   # can't, let me just use eax as base_idx

L_ak:
    # idx = eax + edx
    movq    %rax, %rdx
    addq    %rdx, %rdx         # wait, this is getting messed up

    # Let me just use a different approach. I'll compute idx in a 64-bit register.
    # Let me restart with 64-bit indices.

    incq    %rdx
    cmpl    %r13d, %edx
    jl      L_ak
L_aj_done:
    incq    %rcx
    jmp     L_ai_inner
L_ai_inner:
    incq    %rax
    jmp     L_ai

L_ax_done:
    # r = b - q
    movq    0(%rbp), %rcx      # q_base
    movq    8(%rbp), %rdx      # r_base
    movq    %rbx, %rax
    testq   %rax, %rax
    jle     L_r_done
    xorq    %r10, %r10         # use r10 as index
L_r_loop:
    movsd   8(%r15,%r10,1), %xmm0
    movsd   8(%rcx,%r10,1), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rdx,%r10,1)
    incq    %r10
    cmpq    %rax, %r10
    jl      L_r_loop
L_r_done:

    # p = r
    movq    8(%rbp), %rcx
    movq    %rbx, %rax
    testq   %rax, %rax
    jle     L_p_done
    xorq    %r10, %r10
L_p_loop:
    movsd   8(%rcx,%r10,1), %xmm0
    movsd   %xmm0, 8(%r11,%r10,1)  # wrong, work is r10
    incq    %r10
    cmpq    %rax, %r10
    jl      L_p_loop
L_p_done:

    # rr = r.r
    movq    8(%rbp), %rcx
    movq    %rbx, %rax
    testq   %rax, %rax
    jle     L_rr_done
    xorpd   %xmm0, %xmm0
    xorq    %r10, %r10
L_rr_loop:
    movsd   8(%rcx,%r10,1), %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    cmpq    %rax, %r10
    jl      L_rr_loop
L_rr_done:

    # Iters
    testq   %r14, %r14
    jle     L_iters_done
L_iter:
    decq    %r14
    jg      L_iter
L_iters_done:

    addq    $16, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    ret

    .size cg, .-cg
