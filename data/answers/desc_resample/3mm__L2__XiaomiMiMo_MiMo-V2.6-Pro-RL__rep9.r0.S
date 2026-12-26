# ----------------------------------------------------------------------------
# mm3
# ----------------------------------------------------------------------------
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        # --- frame: keep the sizes/pointers for the three kernels ----------
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $128, %rsp

        movq    %rdi, (%rsp)            # ni
        movq    %rsi, 8(%rsp)           # nj
        movq    %rdx, 16(%rsp)          # nk
        movq    %rcx, 24(%rsp)          # nl
        movq    %r8,  32(%rsp)          # nm
        movq    %r9,  40(%rsp)          # E

        # stack arguments (relative to the current rsp)
        movq    184(%rsp), %rax         # A
        movq    %rax, 48(%rsp)
        movq    192(%rsp), %rax         # B
        movq    %rax, 56(%rsp)
        movq    200(%rsp), %rax         # F
        movq    %rax, 64(%rsp)
        movq    208(%rsp), %rax         # C
        movq    %rax, 72(%rsp)
        movq    216(%rsp), %rax         # D
        movq    %rax, 80(%rsp)
        movq    224(%rsp), %rax         # G
        movq    %rax, 88(%rsp)

        # ================================================================
        #  E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
        # ================================================================
        movq    (%rsp),  %r8            # M = ni
        movq    8(%rsp), %r9            # N = nj
        movq    16(%rsp),%r12           # K = nk
        movq    40(%rsp),%r13           # Out = E
        movq    48(%rsp),%r14           # L = A
        movq    56(%rsp),%r15           # R = B
        GEMM    p1

        # ================================================================
        #  F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
        # ================================================================
        movq    8(%rsp), %r8            # M = nj
        movq    24(%rsp),%r9            # N = nl
        movq    32(%rsp),%r12           # K = nm
        movq    64(%rsp),%r13           # Out = F
        movq    72(%rsp),%r14           # L = C
        movq    80(%rsp),%r15           # R = D
        GEMM    p2

        # ================================================================
        #  G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
        # ================================================================
        movq    (%rsp),  %r8            # M = ni
        movq    24(%rsp),%r9            # N = nl
        movq    8(%rsp), %r12           # K = nj
        movq    88(%rsp),%r13           # Out = G
        movq    40(%rsp),%r14           # L = E
        movq    64(%rsp),%r15           # R = F
        GEMM    p3

        # --- done --------------------------------------------------------
        addq    $128, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
