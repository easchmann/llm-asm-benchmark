# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# E = A*B (ni x nj), F = C*D (nj x nl), G = E*F (ni x nl)

        .text

# MATMUL: Z(m x n) = X(m x p) * Y(p x n)
# registers: r8=m, r9=n, r10=p, r11=X, r12=Y, r13=Z
# clobbers: rax, rbx, rcx, rdx, rdi, r14, r15, ymm0, ymm1
.macro MATMUL
        xorl    %eax, %eax                  # i = 0
.Li\@:
        cmpq    %r8, %rax
        jge     .Ldone\@
        # r14 = &Z[i*n]
        movq    %rax, %r14
        imulq   %r9, %r14
        leaq    (%r13,%r14,8), %r14
        # r15 = &X[i*p]
        movq    %rax, %r15
        imulq   %r10, %r15
        leaq    (%r11,%r15,8), %r15
        # zero Z row
        xorl    %ecx, %ecx
.Lz\@:
        cmpq    %r9, %rcx
        jge     .Lzend\@
        movq    $0, (%r14,%rcx,8)
        incq    %rcx
        jmp     .Lz\@
.Lzend\@:
        xorl    %ebx, %ebx                  # k = 0
        movq    %r12, %rdx                  # rdx = &Y[k*n]
.Lk\@:
        cmpq    %r10, %rbx
        jge     .Lknext\@
        vbroadcastsd (%r15,%rbx,8), %ymm0
        xorl    %ecx, %ecx                  # j = 0
.Lj4\@:
        leaq    4(%rcx), %rdi
        cmpq    %r9, %rdi
        jg      .Ljt\@
        vmovupd (%rdx,%rcx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r14,%rcx,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r14,%rcx,8)
        movq    %rdi, %rcx
        jmp     .Lj4\@
.Ljt\@:
        cmpq    %r9, %rcx
        jge     .Lkend\@
        vmovsd  (%rdx,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r14,%rcx,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r14,%rcx,8)
        incq    %rcx
        jmp     .Ljt\@
.Lkend\@:
        leaq    (%rdx,%r9,8), %rdx
        incq    %rbx
        jmp     .Lk\@
.Lknext\@:
        incq    %rax
        jmp     .Li\@
.Ldone\@:
.endm

        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        # save register args
        movq    %rdi, -48(%rbp)     # ni
        movq    %rsi, -56(%rbp)     # nj
        movq    %rdx, -64(%rbp)     # nk
        movq    %rcx, -72(%rbp)     # nl
        movq    %r8,  -80(%rbp)     # nm
        movq    %r9,  -88(%rbp)     # E
        # stack args: 16=A 24=B 32=F 40=C 48=D 56=G (relative to rbp)

        # ---- E = A * B : m=ni, n=nj, p=nk
        movq    -48(%rbp), %r8
        movq    -56(%rbp), %r9
        movq    -64(%rbp), %r10
        movq    16(%rbp), %r11
        movq    24(%rbp), %r12
        movq    -88(%rbp), %r13
        MATMUL

        # ---- F = C * D : m=nj, n=nl, p=nm
        movq    -56(%rbp), %r8
        movq    -72(%rbp), %r9
        movq    -80(%rbp), %r10
        movq    40(%rbp), %r11
        movq    48(%rbp), %r12
        movq    32(%rbp), %r13
        MATMUL

        # ---- G = E * F : m=ni, n=nl, p=nj
        movq    -48(%rbp), %r8
        movq    -72(%rbp), %r9
        movq    -56(%rbp), %r10
        movq    -88(%rbp), %r11
        movq    32(%rbp), %r12
        movq    56(%rbp), %r13
        MATMUL

        vzeroupper
        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
