# long lu(long n, double *A, long *ipiv)
# LU factorisation with partial pivoting, in place, row-major A.
# rdi = n, rsi = A, rdx = ipiv
        .text
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15
        shlq    $3, %r15                # r15 = row stride in bytes
        xorl    %eax, %eax              # info = 0
        xorl    %r8d, %r8d              # k = 0
        movq    %rsi, %r9               # r9 = &A[k][0]

        vpcmpeqd %xmm7, %xmm7, %xmm7
        vpsrlq  $1, %xmm7, %xmm7        # abs mask

.Lk:
        cmpq    %rdi, %r8
        jge     .Ldone

        # ---- pivot search in column k, rows k..n-1 ----
        leaq    (%r9,%r8,8), %r10       # &A[k][k]
        vmovsd  (%r10), %xmm0
        vandpd  %xmm7, %xmm0, %xmm0     # maxabs
        movq    %r8, %r11               # p = k
        leaq    1(%r8), %rcx
        movq    %r10, %rbx
.Ls:
        cmpq    %rdi, %rcx
        jge     .Lsd
        addq    %r15, %rbx
        vmovsd  (%rbx), %xmm1
        vandpd  %xmm7, %xmm1, %xmm1
        vucomisd %xmm0, %xmm1
        jbe     .Lsn
        vmovapd %xmm1, %xmm0
        movq    %rcx, %r11
.Lsn:
        incq    %rcx
        jmp     .Ls
.Lsd:
        movq    %r11, (%rdx,%r8,8)      # ipiv[k] = p

        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0
        jp      .Lnz
        jne     .Lnz
        # zero pivot column
        testq   %rax, %rax
        jnz     .Lnextk
        leaq    1(%r8), %rax
        jmp     .Lnextk

.Lnz:
        # ---- swap rows k and p if needed ----
        cmpq    %r8, %r11
        je      .Lswd
        movq    %r11, %r12
        imulq   %r15, %r12
        addq    %rsi, %r12              # r12 = &A[p][0]
        xorl    %ecx, %ecx
.Lsw4:
        leaq    4(%rcx), %rbx
        cmpq    %rdi, %rbx
        jg      .Lsw1
        vmovupd (%r9,%rcx,8), %ymm1
        vmovupd (%r12,%rcx,8), %ymm2
        vmovupd %ymm2, (%r9,%rcx,8)
        vmovupd %ymm1, (%r12,%rcx,8)
        movq    %rbx, %rcx
        jmp     .Lsw4
.Lsw1:
        cmpq    %rdi, %rcx
        jge     .Lswd
        vmovsd  (%r9,%rcx,8), %xmm1
        vmovsd  (%r12,%rcx,8), %xmm2
        vmovsd  %xmm2, (%r9,%rcx,8)
        vmovsd  %xmm1, (%r12,%rcx,8)
        incq    %rcx
        jmp     .Lsw1
.Lswd:
        # ---- elimination ----
        vmovsd  (%r9,%r8,8), %xmm0      # pivot value
        leaq    (%r9,%r15), %r12        # row i = k+1
        leaq    1(%r8), %rcx
.Li:
        cmpq    %rdi, %rcx
        jge     .Lnextk
        vmovsd  (%r12,%r8,8), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1     # l = A[i][k] / A[k][k]
        vmovsd  %xmm1, (%r12,%r8,8)
        vbroadcastsd %xmm1, %ymm1
        leaq    1(%r8), %rbx            # j = k+1
.Lj4:
        leaq    4(%rbx), %r13
        cmpq    %rdi, %r13
        jg      .Lj1
        vmulpd  (%r9,%rbx,8), %ymm1, %ymm2
        vmovupd (%r12,%rbx,8), %ymm3
        vsubpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%r12,%rbx,8)
        movq    %r13, %rbx
        jmp     .Lj4
.Lj1:
        cmpq    %rdi, %rbx
        jge     .Ljd
        vmulsd  (%r9,%rbx,8), %xmm1, %xmm2
        vmovsd  (%r12,%rbx,8), %xmm3
        vsubsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r12,%rbx,8)
        incq    %rbx
        jmp     .Lj1
.Ljd:
        addq    %r15, %r12
        incq    %rcx
        jmp     .Li

.Lnextk:
        incq    %r8
        addq    %r15, %r9
        jmp     .Lk

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   lu, .-lu
        .section .note.GNU-stack,"",@progbits
