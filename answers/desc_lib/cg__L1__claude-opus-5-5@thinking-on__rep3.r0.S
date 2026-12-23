# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
        .text
        .globl  cg
        .type   cg, @function

# STENCIL: dst[r15] = A(src[r14])
# uses: rdi=nx-1, rsi=ny-1, rdx=nz-1, r12=ny*nz*8, r13=nz*8, xmm6=6.0
# clobbers: rbx, r8, r9, r10, r11, rcx, xmm0
        .macro STENCIL
        xorl    %ebx, %ebx
        xorl    %r8d, %r8d
.Li\@:
        xorl    %r9d, %r9d
.Lj\@:
        xorl    %r10d, %r10d
.Lk\@:
        leaq    (%r14,%rbx), %rcx
        movsd   (%rcx), %xmm0
        mulsd   %xmm6, %xmm0
        testq   %r8, %r8
        jz      1f
        movq    %rcx, %r11
        subq    %r12, %r11
        subsd   (%r11), %xmm0
1:
        cmpq    %rdi, %r8
        jae     2f
        subsd   (%rcx,%r12), %xmm0
2:
        testq   %r9, %r9
        jz      3f
        movq    %rcx, %r11
        subq    %r13, %r11
        subsd   (%r11), %xmm0
3:
        cmpq    %rsi, %r9
        jae     4f
        subsd   (%rcx,%r13), %xmm0
4:
        testq   %r10, %r10
        jz      5f
        subsd   -8(%rcx), %xmm0
5:
        cmpq    %rdx, %r10
        jae     6f
        subsd   8(%rcx), %xmm0
6:
        movsd   %xmm0, (%r15,%rbx)
        addq    $8, %rbx
        incq    %r10
        cmpq    %rdx, %r10
        jbe     .Lk\@
        incq    %r9
        cmpq    %rsi, %r9
        jbe     .Lj\@
        incq    %r8
        cmpq    %rdi, %r8
        jbe     .Li\@
        .endm

cg:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $40, %rsp
        # locals: 0=b, 8=x, 16=work, 24=iters, 32=N
        movq    %r8, 0(%rsp)
        movq    %r9, 8(%rsp)
        movq    96(%rsp), %rax
        movq    %rax, 16(%rsp)
        movq    %rcx, 24(%rsp)

        movq    %rsi, %rax
        imulq   %rdx, %rax              # ny*nz
        movq    %rax, %r12
        shlq    $3, %r12                # i stride bytes
        imulq   %rdi, %rax              # N
        movq    %rax, 32(%rsp)
        leaq    0(,%rdx,8), %r13        # j stride bytes
        decq    %rdi
        decq    %rsi
        decq    %rdx
        movsd   .LC6(%rip), %xmm6

        # r = A(x)
        movq    8(%rsp), %r14
        movq    16(%rsp), %r15
        STENCIL

        # r = b - r; p = r; rr = r.r
        movq    32(%rsp), %rcx
        movq    16(%rsp), %r8
        leaq    (%r8,%rcx,8), %r9
        movq    0(%rsp), %r10
        xorpd   %xmm7, %xmm7
        xorl    %eax, %eax
.Linit:
        movsd   (%r10,%rax,8), %xmm0
        subsd   (%r8,%rax,8), %xmm0
        movsd   %xmm0, (%r8,%rax,8)
        movsd   %xmm0, (%r9,%rax,8)
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm7
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Linit

.Liter:
        cmpq    $0, 24(%rsp)
        je      .Ldone

        # q = A(p)
        movq    32(%rsp), %rcx
        movq    16(%rsp), %r8
        leaq    (%r8,%rcx,8), %r14
        leaq    (%r14,%rcx,8), %r15
        STENCIL

        movq    32(%rsp), %rcx
        movq    16(%rsp), %r8           # r
        leaq    (%r8,%rcx,8), %r9       # p
        leaq    (%r9,%rcx,8), %r10      # q
        movq    8(%rsp), %r11           # x

        # pq = p.q
        xorpd   %xmm1, %xmm1
        xorl    %eax, %eax
.Ldot:
        movsd   (%r9,%rax,8), %xmm0
        mulsd   (%r10,%rax,8), %xmm0
        addsd   %xmm0, %xmm1
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Ldot

        movapd  %xmm7, %xmm2
        divsd   %xmm1, %xmm2            # alpha

        # x += alpha*p; r -= alpha*q; rrnew = r.r
        xorpd   %xmm4, %xmm4
        xorl    %eax, %eax
.Lupd:
        movsd   (%r9,%rax,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%r11,%rax,8), %xmm0
        movsd   %xmm0, (%r11,%rax,8)
        movsd   (%r10,%rax,8), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   (%r8,%rax,8), %xmm3
        subsd   %xmm0, %xmm3
        movsd   %xmm3, (%r8,%rax,8)
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm4
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lupd

        movapd  %xmm4, %xmm5
        divsd   %xmm7, %xmm5            # beta

        # p = r + beta*p
        xorl    %eax, %eax
.Lpup:
        movsd   (%r9,%rax,8), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   (%r8,%rax,8), %xmm0
        movsd   %xmm0, (%r9,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lpup

        movapd  %xmm4, %xmm7
        decq    24(%rsp)
        jmp     .Liter

.Ldone:
        movapd  %xmm7, %xmm0
        addq    $40, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   cg, .-cg

        .section .rodata
        .align  8
.LC6:
        .double 6.0

        .section .note.GNU-stack,"",@progbits
