# long lu(long n, double *A, long *ipiv)
# Arguments: rdi = n, rsi = A, rdx = ipiv. Returns info in rax.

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

        xorl    %eax, %eax              # info = 0
        leaq    0(,%rdi,8), %r9         # r9 = row stride in bytes
        xorl    %r8d, %r8d              # k = 0
        movq    %rsi, %r11              # r11 = &A[k][0]

        vpcmpeqd %xmm7, %xmm7, %xmm7
        vpsrlq  $1, %xmm7, %xmm7        # mask that clears the sign bit (fabs)
        vxorpd  %xmm6, %xmm6, %xmm6     # 0.0

.Lkloop:
        # ---- pivot search: smallest row index with the largest |A[i][k]| ----
        leaq    (%r11,%r8,8), %r12      # r12 = &A[k][k]
        vmovsd  (%r12), %xmm0
        vandpd  %xmm7, %xmm0, %xmm0     # max = |A[k][k]|
        movq    %r8, %rbx               # p = k
        leaq    1(%r8), %rcx            # i = k+1
        leaq    (%r12,%r9), %r13        # r13 = &A[i][k]
.Lpiv:
        cmpq    %rdi, %rcx
        jge     .Lpivdone
        vmovsd  (%r13), %xmm1
        vandpd  %xmm7, %xmm1, %xmm1
        vucomisd %xmm0, %xmm1           # strict |A[i][k]| > max keeps the first maximum
        jbe     .Lpivnext
        vmovapd %xmm1, %xmm0
        movq    %rcx, %rbx
.Lpivnext:
        incq    %rcx
        addq    %r9, %r13
        jmp     .Lpiv
.Lpivdone:
        movq    %rbx, (%rdx,%r8,8)      # ipiv[k] = p

        movq    %rbx, %r14
        imulq   %r9, %r14
        addq    %rsi, %r14              # r14 = &A[p][0]
        vmovsd  (%r14,%r8,8), %xmm2     # A[p][k]
        vucomisd %xmm6, %xmm2
        jp      .Lnonzero               # NaN counts as nonzero
        jne     .Lnonzero
        # ---- zero pivot ----
        testq   %rax, %rax
        jne     .Lupdate
        leaq    1(%r8), %rax            # info = k+1
        jmp     .Lupdate

.Lnonzero:
        # ---- swap rows k and p (all n columns) ----
        cmpq    %r8, %rbx
        je      .Lscale
        xorl    %ecx, %ecx
.Lswap:
        movq    (%r11,%rcx,8), %r15
        movq    (%r14,%rcx,8), %rbp
        movq    %rbp, (%r11,%rcx,8)
        movq    %r15, (%r14,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lswap
.Lscale:
        # ---- A[i][k] /= A[k][k] for i > k; xmm2 holds the pivot ----
        leaq    1(%r8), %rcx
        leaq    (%r12,%r9), %r13
.Lscl:
        cmpq    %rdi, %rcx
        jge     .Lupdate
        vmovsd  (%r13), %xmm1
        vdivsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%r13)
        incq    %rcx
        addq    %r9, %r13
        jmp     .Lscl

.Lupdate:
        # ---- A[i][j] -= A[i][k] * A[k][j] for i, j > k ----
        leaq    1(%r8), %r10            # i = k+1
        leaq    (%r11,%r9), %r13        # r13 = &A[i][0]
.Luprow:
        cmpq    %rdi, %r10
        jge     .Lnextk
        vbroadcastsd (%r13,%r8,8), %ymm3    # A[i][k]
        leaq    1(%r8), %rcx            # j = k+1
.Lup4:
        leaq    4(%rcx), %rbp
        cmpq    %rdi, %rbp
        jg      .Lup1
        vmovupd (%r11,%rcx,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovupd (%r13,%rcx,8), %ymm5
        vsubpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r13,%rcx,8)
        movq    %rbp, %rcx
        jmp     .Lup4
.Lup1:
        cmpq    %rdi, %rcx
        jge     .Lupnext
        vmovsd  (%r11,%rcx,8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vmovsd  (%r13,%rcx,8), %xmm5
        vsubsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r13,%rcx,8)
        incq    %rcx
        jmp     .Lup1
.Lupnext:
        incq    %r10
        addq    %r9, %r13
        jmp     .Luprow

.Lnextk:
        incq    %r8
        addq    %r9, %r11
        cmpq    %rdi, %r8
        jl      .Lkloop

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
