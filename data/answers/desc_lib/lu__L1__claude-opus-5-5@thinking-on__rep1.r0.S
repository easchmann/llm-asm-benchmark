# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv; returns info in rax
        .text
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              # n
        leaq    (,%rdi,8), %r14         # row stride in bytes
        xorl    %eax, %eax              # info = 0
        xorl    %r8d, %r8d              # k = 0
        movq    %rsi, %r10              # r10 = &A[k][0]
        movabsq $0x7fffffffffffffff, %rcx
        vmovq   %rcx, %xmm7             # abs mask

.Lk:
        cmpq    %r15, %r8
        jge     .Ldone

        # ---- pivot search ----
        leaq    (%r10,%r8,8), %r11      # &A[k][k]
        vmovsd  (%r11), %xmm0
        vandpd  %xmm7, %xmm0, %xmm0     # max = |A[k][k]|
        movq    %r8, %r12               # p = k
        leaq    1(%r8), %rcx            # i = k+1
        movq    %r11, %rbx
.Lps:
        cmpq    %r15, %rcx
        jge     .Lpsdone
        addq    %r14, %rbx              # &A[i][k]
        vmovsd  (%rbx), %xmm1
        vandpd  %xmm7, %xmm1, %xmm1
        vucomisd %xmm0, %xmm1
        jbe     .Lpsnext                # not strictly greater (or unordered)
        vmovapd %xmm1, %xmm0
        movq    %rcx, %r12
.Lpsnext:
        incq    %rcx
        jmp     .Lps
.Lpsdone:
        movq    %r12, (%rdx,%r8,8)      # ipiv[k] = p

        movq    %r12, %r13
        imulq   %r14, %r13
        addq    %rsi, %r13              # r13 = &A[p][0]
        vmovsd  (%r13,%r8,8), %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0
        jp      .Lnonzero
        jne     .Lnonzero
        # zero pivot
        testq   %rax, %rax
        jnz     .Lupdate
        leaq    1(%r8), %rax
        jmp     .Lupdate

.Lnonzero:
        cmpq    %r8, %r12
        je      .Ldiv
        # ---- swap rows k and p ----
        xorl    %ecx, %ecx
        movq    %r15, %rbx
        andq    $-4, %rbx
.Lsw4:
        cmpq    %rbx, %rcx
        jge     .Lsw1
        vmovupd (%r10,%rcx,8), %ymm1
        vmovupd (%r13,%rcx,8), %ymm2
        vmovupd %ymm2, (%r10,%rcx,8)
        vmovupd %ymm1, (%r13,%rcx,8)
        addq    $4, %rcx
        jmp     .Lsw4
.Lsw1:
        cmpq    %r15, %rcx
        jge     .Ldiv
        vmovsd  (%r10,%rcx,8), %xmm1
        vmovsd  (%r13,%rcx,8), %xmm2
        vmovsd  %xmm2, (%r10,%rcx,8)
        vmovsd  %xmm1, (%r13,%rcx,8)
        incq    %rcx
        jmp     .Lsw1

.Ldiv:
        # ---- scale column below pivot ----
        vmovsd  (%r10,%r8,8), %xmm0     # pivot
        leaq    1(%r8), %rcx
        leaq    (%r10,%r8,8), %rbx
.Ldl:
        cmpq    %r15, %rcx
        jge     .Lupdate
        addq    %r14, %rbx
        vmovsd  (%rbx), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rbx)
        incq    %rcx
        jmp     .Ldl

.Lupdate:
        # ---- trailing submatrix update ----
        movq    %r15, %r9
        subq    %r8, %r9
        decq    %r9                     # m = n-k-1
        jle     .Lnextk
        movq    %r9, %rbp
        andq    $-4, %rbp
        leaq    8(%r10,%r8,8), %r11     # &A[k][k+1]
        movq    %r11, %rbx
        leaq    1(%r8), %rcx            # i = k+1
.Lui:
        cmpq    %r15, %rcx
        jge     .Lnextk
        addq    %r14, %rbx              # &A[i][k+1]
        vbroadcastsd -8(%rbx), %ymm1    # A[i][k]
        xorl    %r12d, %r12d
.Luj4:
        cmpq    %rbp, %r12
        jge     .Luj1
        vmulpd  (%r11,%r12,8), %ymm1, %ymm3
        vmovupd (%rbx,%r12,8), %ymm4
        vsubpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%rbx,%r12,8)
        addq    $4, %r12
        jmp     .Luj4
.Luj1:
        cmpq    %r9, %r12
        jge     .Luinext
        vmovsd  (%r11,%r12,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  (%rbx,%r12,8), %xmm4
        vsubsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%rbx,%r12,8)
        incq    %r12
        jmp     .Luj1
.Luinext:
        incq    %rcx
        jmp     .Lui

.Lnextk:
        incq    %r8
        addq    %r14, %r10
        jmp     .Lk

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   lu, .-lu
        .section .note.GNU-stack,"",@progbits
