# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
# Unpreconditioned CG on 3D 7-point Laplacian with zero Dirichlet boundary.

        .text

# out[idx] = 6*u[idx] - sum of in-grid neighbours
# u pointer in %r9, out pointer in %r15, nx=%rdi ny=%rsi nz=%rdx nynz=%rbx
# stack: 0=nx-1, 8=ny-1, 16=nz-1 ; xmm7 = 6.0
# clobbers rax, rcx, r8, r10, r11, xmm0
.macro MATVEC
        xorl    %ecx, %ecx
        xorl    %eax, %eax
.Li\@:
        xorl    %r10d, %r10d
.Lj\@:
        xorl    %r11d, %r11d
.Lk\@:
        movsd   (%r9,%rcx,8), %xmm0
        mulsd   %xmm7, %xmm0
        testq   %r11, %r11
        jz      1f
        subsd   -8(%r9,%rcx,8), %xmm0
1:
        cmpq    16(%rsp), %r11
        jae     2f
        subsd   8(%r9,%rcx,8), %xmm0
2:
        testq   %r10, %r10
        jz      3f
        movq    %rcx, %r8
        subq    %rdx, %r8
        subsd   (%r9,%r8,8), %xmm0
3:
        cmpq    8(%rsp), %r10
        jae     4f
        leaq    (%rcx,%rdx), %r8
        subsd   (%r9,%r8,8), %xmm0
4:
        testq   %rax, %rax
        jz      5f
        movq    %rcx, %r8
        subq    %rbx, %r8
        subsd   (%r9,%r8,8), %xmm0
5:
        cmpq    0(%rsp), %rax
        jae     6f
        leaq    (%rcx,%rbx), %r8
        subsd   (%r9,%r8,8), %xmm0
6:
        movsd   %xmm0, (%r15,%rcx,8)
        incq    %rcx
        incq    %r11
        cmpq    %rdx, %r11
        jb      .Lk\@
        incq    %r10
        cmpq    %rsi, %r10
        jb      .Lj\@
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Li\@
.endm

        .globl  cg
        .type   cg, @function
cg:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $40, %rsp

        movq    96(%rsp), %r13          # r = work
        movq    %rsi, %rbx
        imulq   %rdx, %rbx              # nynz
        movq    %rbx, %r12
        imulq   %rdi, %r12              # N
        leaq    (%r13,%r12,8), %r14     # p
        leaq    (%r14,%r12,8), %r15     # q

        leaq    -1(%rdi), %rax
        movq    %rax, 0(%rsp)
        leaq    -1(%rsi), %rax
        movq    %rax, 8(%rsp)
        leaq    -1(%rdx), %rax
        movq    %rax, 16(%rsp)
        movq    %rcx, 24(%rsp)          # iters
        movq    %r8, 32(%rsp)           # b
        movq    %r9, %rbp               # x

        movl    $6, %eax
        cvtsi2sdl %eax, %xmm7

        # q = A x
        movq    %rbp, %r9
        MATVEC

        # r = b - q ; p = r ; rr = r.r
        movq    32(%rsp), %r8
        xorl    %ecx, %ecx
        xorpd   %xmm6, %xmm6
.Linit:
        movsd   (%r8,%rcx,8), %xmm0
        subsd   (%r15,%rcx,8), %xmm0
        movsd   %xmm0, (%r13,%rcx,8)
        movsd   %xmm0, (%r14,%rcx,8)
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm6
        incq    %rcx
        cmpq    %r12, %rcx
        jb      .Linit

        cmpq    $0, 24(%rsp)
        je      .Ldone

.Liter:
        # q = A p
        movq    %r14, %r9
        MATVEC

        # pAp
        xorl    %ecx, %ecx
        xorpd   %xmm1, %xmm1
.Lpap:
        movsd   (%r14,%rcx,8), %xmm0
        mulsd   (%r15,%rcx,8), %xmm0
        addsd   %xmm0, %xmm1
        incq    %rcx
        cmpq    %r12, %rcx
        jb      .Lpap

        movapd  %xmm6, %xmm2
        divsd   %xmm1, %xmm2            # alpha

        # x += alpha p ; r -= alpha q ; newrr
        xorl    %ecx, %ecx
        xorpd   %xmm3, %xmm3
.Lupd:
        movsd   (%r14,%rcx,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%rbp,%rcx,8), %xmm0
        movsd   %xmm0, (%rbp,%rcx,8)
        movsd   (%r15,%rcx,8), %xmm1
        mulsd   %xmm2, %xmm1
        movsd   (%r13,%rcx,8), %xmm0
        subsd   %xmm1, %xmm0
        movsd   %xmm0, (%r13,%rcx,8)
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm3
        incq    %rcx
        cmpq    %r12, %rcx
        jb      .Lupd

        movapd  %xmm3, %xmm4
        divsd   %xmm6, %xmm4            # beta
        movapd  %xmm3, %xmm6            # rr = newrr

        # p = r + beta p
        xorl    %ecx, %ecx
.Lpup:
        movsd   (%r14,%rcx,8), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   (%r13,%rcx,8), %xmm0
        movsd   %xmm0, (%r14,%rcx,8)
        incq    %rcx
        cmpq    %r12, %rcx
        jb      .Lpup

        decq    24(%rsp)
        jnz     .Liter

.Ldone:
        movapd  %xmm6, %xmm0
        addq    $40, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   cg, .-cg

        .section .note.GNU-stack,"",@progbits
