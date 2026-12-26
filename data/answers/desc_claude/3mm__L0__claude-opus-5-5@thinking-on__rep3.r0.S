# mm3: x86-64 Linux, System V ABI, GNU as AT&T syntax. Uses AVX only (no FMA).
# Computes E = A*B, then F = C*D, then G = E*F.
# Each product uses an i-k-j loop order. Every output element is still
# accumulated in ascending k order, starting from 0.0, with separate multiply
# and add steps. This gives the same rounding as the reference C code.

        .text

# MATMUL computes Out[M x N] = X[M x K] * Y[K x N]. All matrices are row-major.
# Inputs:   r8 = M, r9 = N, r10 = K, r11 = X, r12 = Y, r13 = Out
# Clobbers: rax, rbx, rcx, rdx, rbp, r14, r15, ymm0-ymm2
.macro MATMUL
        movq    %r9, %rcx
        andq    $-4, %rcx               # rcx = N rounded down to a multiple of 4
        xorl    %r14d, %r14d            # i = 0
        movq    %r11, %rbx              # rbx = &X[i*K]
        movq    %r13, %rdx              # rdx = &Out[i*N]
.Li\@:
        cmpq    %r8, %r14
        jge     .Ldone\@
        # Zero the output row.
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lz4\@:
        cmpq    %rcx, %rax
        jge     .Lz1\@
        vmovupd %ymm0, (%rdx,%rax,8)
        addq    $4, %rax
        jmp     .Lz4\@
.Lz1\@:
        cmpq    %r9, %rax
        jge     .Lzend\@
        vmovsd  %xmm0, (%rdx,%rax,8)
        incq    %rax
        jmp     .Lz1\@
.Lzend\@:
        xorl    %r15d, %r15d            # k = 0
        movq    %r12, %rbp              # rbp = &Y[k*N]
.Lk\@:
        cmpq    %r10, %r15
        jge     .Lkdone\@
        vbroadcastsd (%rbx,%r15,8), %ymm1
        xorl    %eax, %eax
.Lj4\@:
        cmpq    %rcx, %rax
        jge     .Lj1\@
        vmulpd  (%rbp,%rax,8), %ymm1, %ymm2
        vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%rdx,%rax,8)
        addq    $4, %rax
        jmp     .Lj4\@
.Lj1\@:
        cmpq    %r9, %rax
        jge     .Ljend\@
        vmulsd  (%rbp,%rax,8), %xmm1, %xmm2
        vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx,%rax,8)
        incq    %rax
        jmp     .Lj1\@
.Ljend\@:
        incq    %r15
        leaq    (%rbp,%r9,8), %rbp
        jmp     .Lk\@
.Lkdone\@:
        incq    %r14
        leaq    (%rbx,%r10,8), %rbx
        leaq    (%rdx,%r9,8), %rdx
        jmp     .Li\@
.Ldone\@:
.endm

        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp
        # Saved register arguments:
        #   0 = ni, 8 = nj, 16 = nk, 24 = nl, 32 = nm, 40 = E
        movq    %rdi, 0(%rsp)
        movq    %rsi, 8(%rsp)
        movq    %rdx, 16(%rsp)
        movq    %rcx, 24(%rsp)
        movq    %r8, 32(%rsp)
        movq    %r9, 40(%rsp)
        # Stack arguments:
        #   104 = A, 112 = B, 120 = F, 128 = C, 136 = D, 144 = G

        # E = A * B   (ni x nk) * (nk x nj)
        movq    0(%rsp), %r8
        movq    8(%rsp), %r9
        movq    16(%rsp), %r10
        movq    104(%rsp), %r11
        movq    112(%rsp), %r12
        movq    40(%rsp), %r13
        MATMUL

        # F = C * D   (nj x nm) * (nm x nl)
        movq    8(%rsp), %r8
        movq    24(%rsp), %r9
        movq    32(%rsp), %r10
        movq    128(%rsp), %r11
        movq    136(%rsp), %r12
        movq    120(%rsp), %r13
        MATMUL

        # G = E * F   (ni x nj) * (nj x nl)
        movq    0(%rsp), %r8
        movq    24(%rsp), %r9
        movq    8(%rsp), %r10
        movq    40(%rsp), %r11
        movq    120(%rsp), %r12
        movq    144(%rsp), %r13
        MATMUL

        vzeroupper
        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
