    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Grab stack-passed args (B, C, D) before adjusting rsp further.
    # After the 6 pushes above, the caller's stack args (which were at
    # [orig_rsp+8], [orig_rsp+16], [orig_rsp+24]) are now at
    # [rsp+56], [rsp+64], [rsp+72].
    movq    56(%rsp), %rax     # B
    movq    64(%rsp), %r10    # C
    movq    72(%rsp), %r11    # D

    subq    $80, %rsp

    # Local frame layout:
    # 0:  ni    8: nj    16: nk   24: nl
    # 32: tmp  40: A     48: B    56: C   64: D
    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8,  32(%rsp)
    movq    %r9,  40(%rsp)
    movq    %rax, 48(%rsp)
    movq    %r10, 56(%rsp)
    movq    %r11, 64(%rsp)

    # xmm0 = alpha, xmm1 = beta (already there from caller, kept as-is)

    # ---------------- Loop 1: tmp[i,j] = sum_k alpha*A[i,k]*B[k,j] ----------------
    xorq    %r12, %r12            # i = 0
.L1_outer:
    movq    0(%rsp), %rax         # ni
    cmpq    %rax, %r12
    jge     .L1_done

    xorq    %r13, %r13            # j = 0
.L1_mid:
    movq    8(%rsp), %rax         # nj
    cmpq    %rax, %r13
    jge     .L1_mid_done

    xorpd   %xmm2, %xmm2          # sum = 0
    xorq    %r14, %r14            # k = 0
.L1_inner:
    movq    16(%rsp), %rax        # nk
    cmpq    %rax, %r14
    jge     .L1_inner_done

    movq    %r12, %rax
    imulq   16(%rsp), %rax        # i*nk
    addq    %r14, %rax            # i*nk+k
    movq    40(%rsp), %rcx        # A base
    movsd   (%rcx,%rax,8), %xmm3  # A[i*nk+k]

    movq    %r14, %rax
    imulq   8(%rsp), %rax         # k*nj
    addq    %r13, %rax            # k*nj+j
    movq    48(%rsp), %rcx        # B base
    movsd   (%rcx,%rax,8), %xmm4  # B[k*nj+j]

    mulsd   %xmm4, %xmm3          # A*B
    mulsd   %xmm0, %xmm3          # alpha*A*B
    addsd   %xmm3, %xmm2          # sum += ...

    incq    %r14
    jmp     .L1_inner
.L1_inner_done:
    movq    %r12, %rax
    imulq   8(%rsp), %rax         # i*nj
    addq    %r13, %rax            # i*nj+j
    movq    32(%rsp), %rcx        # tmp base
    movsd   %xmm2, (%rcx,%rax,8)

    incq    %r13
    jmp     .L1_mid
.L1_mid_done:
    incq    %r12
    jmp     .L1_outer
.L1_done:

    # ---------------- Loop 2: D[i,j] = beta*D[i,j] + sum_k tmp[i,k]*C[k,j] ----------------
    xorq    %r12, %r12            # i = 0
.L2_outer:
    movq    0(%rsp), %rax         # ni
    cmpq    %rax, %r12
    jge     .L2_done

    xorq    %r13, %r13            # j = 0
.L2_mid:
    movq    24(%rsp), %rax        # nl
    cmpq    %rax, %r13
    jge     .L2_mid_done

    movq    %r12, %rax
    imulq   24(%rsp), %rax        # i*nl
    addq    %r13, %rax            # i*nl+j
    movq    64(%rsp), %rcx        # D base
    movsd   (%rcx,%rax,8), %xmm2  # D value
    mulsd   %xmm1, %xmm2          # D *= beta

    xorq    %r14, %r14            # k = 0
.L2_inner:
    movq    8(%rsp), %rax         # nj (bound for k)
    cmpq    %rax, %r14
    jge     .L2_inner_done

    movq    %r12, %rax
    imulq   8(%rsp), %rax         # i*nj
    addq    %r14, %rax            # i*nj+k
    movq    32(%rsp), %rcx        # tmp base
    movsd   (%rcx,%rax,8), %xmm4  # tmp[i,k]

    movq    %r14, %rax
    imulq   24(%rsp), %rax        # k*nl
    addq    %r13, %rax            # k*nl+j
    movq    56(%rsp), %rcx        # C base
    movsd   (%rcx,%rax,8), %xmm5  # C[k,j]

    mulsd   %xmm5, %xmm4          # tmp*C
    addsd   %xmm4, %xmm2          # D accumulate

    incq    %r14
    jmp     .L2_inner
.L2_inner_done:
    movq    %r12, %rax
    imulq   24(%rsp), %rax        # i*nl
    addq    %r13, %rax            # i*nl+j
    movq    64(%rsp), %rcx        # D base
    movsd   %xmm2, (%rcx,%rax,8)

    incq    %r13
    jmp     .L2_mid
.L2_mid_done:
    incq    %r12
    jmp     .L2_outer
.L2_done:

    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2
