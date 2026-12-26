# long lu(long n, double *A, long *ipiv)
# In-place LU factorization with partial pivoting (row-major A).
# Argument registers: rdi = n, rsi = A, rdx = ipiv. Returns info in rax.

        .section .rodata
        .align 16
.Labsmask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff

        .text
        .globl lu
        .type lu, @function
lu:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        xorl    %eax, %eax              # info = 0
        movq    %rdi, %r8
        shlq    $3, %r8                 # r8 = row stride in bytes
        xorl    %ecx, %ecx              # k = 0
        movq    %rsi, %r9               # r9 = &A[k][0]
        vmovupd .Labsmask(%rip), %xmm7

.Lk:
        cmpq    %rdi, %rcx
        jge     .Ldone

        # ---- pivot search ----
        leaq    (%r9,%rcx,8), %r10      # &A[k][k]
        vmovsd  (%r10), %xmm1
        vandpd  %xmm7, %xmm1, %xmm1     # max = |A[k][k]|
        movq    %rcx, %r12              # p = k
        leaq    1(%rcx), %r11           # i = k+1
        movq    %r10, %r13
.Lps:
        cmpq    %rdi, %r11
        jge     .Lpe
        addq    %r8, %r13               # &A[i][k]
        vmovsd  (%r13), %xmm2
        vandpd  %xmm7, %xmm2, %xmm2
        vucomisd %xmm1, %xmm2
        jbe     .Lpnext                 # only strictly greater updates
        vmovapd %xmm2, %xmm1
        movq    %r11, %r12
.Lpnext:
        incq    %r11
        jmp     .Lps
.Lpe:
        movq    %r12, (%rdx,%rcx,8)     # ipiv[k] = p

        movq    %r12, %r14
        imulq   %r8, %r14
        addq    %rsi, %r14              # r14 = &A[p][0]
        vmovsd  (%r14,%rcx,8), %xmm0
        vxorpd  %xmm3, %xmm3, %xmm3
        vucomisd %xmm3, %xmm0
        jne     .Lnz
        jp      .Lnz
        # pivot is zero
        testq   %rax, %rax
        jnz     .Lupd
        leaq    1(%rcx), %rax
        jmp     .Lupd

.Lnz:
        cmpq    %rcx, %r12
        je      .Lnoswap
        # ---- swap rows k and p ----
        xorl    %ebx, %ebx
.Ls4:
        leaq    4(%rbx), %r10
        cmpq    %rdi, %r10
        jg      .Ls1
        vmovupd (%r9,%rbx,8), %ymm1
        vmovupd (%r14,%rbx,8), %ymm2
        vmovupd %ymm2, (%r9,%rbx,8)
        vmovupd %ymm1, (%r14,%rbx,8)
        movq    %r10, %rbx
        jmp     .Ls4
.Ls1:
        cmpq    %rdi, %rbx
        jge     .Lnoswap
        vmovsd  (%r9,%rbx,8), %xmm1
        vmovsd  (%r14,%rbx,8), %xmm2
        vmovsd  %xmm2, (%r9,%rbx,8)
        vmovsd  %xmm1, (%r14,%rbx,8)
        incq    %rbx
        jmp     .Ls1

.Lnoswap:
        # ---- scale column below pivot ----
        vmovsd  (%r9,%rcx,8), %xmm0     # pivot A[k][k]
        leaq    (%r9,%rcx,8), %r13
        leaq    1(%rcx), %r11
.Ld:
        cmpq    %rdi, %r11
        jge     .Lupd
        addq    %r8, %r13
        vmovsd  (%r13), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r13)
        incq    %r11
        jmp     .Ld

.Lupd:
        # ---- trailing submatrix update ----
        leaq    1(%rcx), %r15           # first column k+1
        movq    %r15, %r11              # i = k+1
        movq    %r9, %r13               # row pointer
.Li:
        cmpq    %rdi, %r11
        jge     .Lnextk
        addq    %r8, %r13               # &A[i][0]
        vbroadcastsd (%r13,%rcx,8), %ymm0   # A[i][k]
        movq    %r15, %rbx              # j = k+1
.Lj4:
        leaq    4(%rbx), %r14
        cmpq    %rdi, %r14
        jg      .Lj1
        vmovupd (%r9,%rbx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r13,%rbx,8), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rbx,8)
        movq    %r14, %rbx
        jmp     .Lj4
.Lj1:
        cmpq    %rdi, %rbx
        jge     .Ljend
        vmovsd  (%r9,%rbx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r13,%rbx,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rbx,8)
        incq    %rbx
        jmp     .Lj1
.Ljend:
        incq    %r11
        jmp     .Li

.Lnextk:
        incq    %rcx
        addq    %r8, %r9
        jmp     .Lk

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size lu, .-lu
        .section .note.GNU-stack,"",@progbits
