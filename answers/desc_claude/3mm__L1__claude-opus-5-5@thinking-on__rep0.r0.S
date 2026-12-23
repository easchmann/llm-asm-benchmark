# mm3: G = (A*B) * (C*D)
#   E (ni x nj) = A (ni x nk) * B (nk x nj)
#   F (nj x nl) = C (nj x nm) * D (nm x nl)
#   G (ni x nl) = E (ni x nj) * F (nj x nl)
#
# Register use inside the MATMUL macro:
#   r8 = n (rows of X)      r9  = p (cols of X / Z)   r10 = q (cols of Y / rows of Z)
#   r11 = X                 r12 = Y                   r13 = Z
#   rax = i  rbx = k  rcx = j  rdx = X row  rsi = Y row  rdi = Z row
#   r14 = p rounded down to a multiple of 4

        .text
        .globl  mm3
        .type   mm3, @function

.macro MATMUL
        xorl    %eax, %eax
        movq    %r11, %rdx
        movq    %r12, %rsi
        movq    %r9, %r14
        andq    $-4, %r14
1:
        # zero row X[i][*]
        xorl    %ecx, %ecx
        vxorpd  %ymm0, %ymm0, %ymm0
2:
        cmpq    %r14, %rcx
        jae     3f
        vmovupd %ymm0, (%rdx,%rcx,8)
        addq    $4, %rcx
        jmp     2b
3:
        cmpq    %r9, %rcx
        jae     4f
        vmovsd  %xmm0, (%rdx,%rcx,8)
        incq    %rcx
        jmp     3b
4:
        xorl    %ebx, %ebx
        movq    %r13, %rdi
5:
        vbroadcastsd (%rsi,%rbx,8), %ymm1
        xorl    %ecx, %ecx
6:
        cmpq    %r14, %rcx
        jae     7f
        vmulpd  (%rdi,%rcx,8), %ymm1, %ymm2
        vaddpd  (%rdx,%rcx,8), %ymm2, %ymm2
        vmovupd %ymm2, (%rdx,%rcx,8)
        addq    $4, %rcx
        jmp     6b
7:
        cmpq    %r9, %rcx
        jae     8f
        vmulsd  (%rdi,%rcx,8), %xmm1, %xmm2
        vaddsd  (%rdx,%rcx,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx,%rcx,8)
        incq    %rcx
        jmp     7b
8:
        leaq    (%rdi,%r9,8), %rdi
        incq    %rbx
        cmpq    %r10, %rbx
        jb      5b

        leaq    (%rdx,%r9,8), %rdx
        leaq    (%rsi,%r10,8), %rsi
        incq    %rax
        cmpq    %r8, %rax
        jb      1b
.endm

mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp

        # locals
        movq    %rdi, 0(%rsp)       # ni
        movq    %rsi, 8(%rsp)       # nj
        movq    %rdx, 16(%rsp)      # nk
        movq    %rcx, 24(%rsp)      # nl
        movq    %r8, 32(%rsp)       # nm
        movq    %r9, 40(%rsp)       # E
        # stack args: 104=A 112=B 120=F 128=C 136=D 144=G

        # E = A * B : n=ni, p=nj, q=nk
        movq    0(%rsp), %r8
        movq    8(%rsp), %r9
        movq    16(%rsp), %r10
        movq    40(%rsp), %r11
        movq    104(%rsp), %r12
        movq    112(%rsp), %r13
        MATMUL

        # F = C * D : n=nj, p=nl, q=nm
        movq    8(%rsp), %r8
        movq    24(%rsp), %r9
        movq    32(%rsp), %r10
        movq    120(%rsp), %r11
        movq    128(%rsp), %r12
        movq    136(%rsp), %r13
        MATMUL

        # G = E * F : n=ni, p=nl, q=nj
        movq    0(%rsp), %r8
        movq    24(%rsp), %r9
        movq    8(%rsp), %r10
        movq    144(%rsp), %r11
        movq    40(%rsp), %r12
        movq    120(%rsp), %r13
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
