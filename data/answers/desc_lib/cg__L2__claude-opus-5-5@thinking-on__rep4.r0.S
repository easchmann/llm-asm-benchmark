# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)

        .section .rodata
        .align 8
.Lsix:  .double 6.0

        .text

# v = A u   (7-point Laplacian, zero Dirichlet boundary)
# uses: rax(i) rbx(j) rcx(k) rdx(idx) rsi(src) rdi(dst) r11 xmm0
# expects: r12=nx r13=ny r14=nz r15=ny*nz r8=nx-1 r9=ny-1 r10=nz-1
.macro STENCIL src, dst
        movq    \src, %rsi
        movq    \dst, %rdi
        xorl    %edx, %edx
        xorl    %eax, %eax
1:
        xorl    %ebx, %ebx
2:
        xorl    %ecx, %ecx
3:
        movsd   (%rsi,%rdx,8), %xmm0
        mulsd   .Lsix(%rip), %xmm0
        testq   %rax, %rax
        jz      4f
        movq    %rdx, %r11
        subq    %r15, %r11
        subsd   (%rsi,%r11,8), %xmm0
4:
        cmpq    %r8, %rax
        jae     5f
        leaq    (%rdx,%r15), %r11
        subsd   (%rsi,%r11,8), %xmm0
5:
        testq   %rbx, %rbx
        jz      6f
        movq    %rdx, %r11
        subq    %r14, %r11
        subsd   (%rsi,%r11,8), %xmm0
6:
        cmpq    %r9, %rbx
        jae     7f
        leaq    (%rdx,%r14), %r11
        subsd   (%rsi,%r11,8), %xmm0
7:
        testq   %rcx, %rcx
        jz      8f
        subsd   -8(%rsi,%rdx,8), %xmm0
8:
        cmpq    %r10, %rcx
        jae     9f
        subsd   8(%rsi,%rdx,8), %xmm0
9:
        movsd   %xmm0, (%rdi,%rdx,8)
        incq    %rdx
        incq    %rcx
        cmpq    %r14, %rcx
        jb      3b
        incq    %rbx
        cmpq    %r13, %rbx
        jb      2b
        incq    %rax
        cmpq    %r12, %rax
        jb      1b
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
        subq    $56, %rsp
        # 7th arg (work) now at 56+48+8 = 112(%rsp)

        movq    %rdi, %r12              # nx
        movq    %rsi, %r13              # ny
        movq    %rdx, %r14              # nz
        movq    %rcx, 0(%rsp)           # iters
        movq    %r8, 8(%rsp)            # b
        movq    %r9, 16(%rsp)           # x
        movq    112(%rsp), %rax         # work

        movq    %r13, %r15
        imulq   %r14, %r15              # plane = ny*nz
        movq    %r15, %rcx
        imulq   %r12, %rcx              # N
        movq    %rcx, 24(%rsp)

        movq    %rax, 32(%rsp)          # r
        leaq    (%rax,%rcx,8), %rax
        movq    %rax, 40(%rsp)          # p
        leaq    (%rax,%rcx,8), %rax
        movq    %rax, 48(%rsp)          # q

        leaq    -1(%r12), %r8
        leaq    -1(%r13), %r9
        leaq    -1(%r14), %r10

        # q = A x
        STENCIL 16(%rsp), 48(%rsp)

        # r = b - q ; p = r ; rr = r.r
        movq    8(%rsp), %rsi
        movq    48(%rsp), %rdi
        movq    32(%rsp), %rax
        movq    40(%rsp), %rbx
        movq    24(%rsp), %rcx
        xorl    %edx, %edx
        xorpd   %xmm7, %xmm7
.Linit:
        movsd   (%rsi,%rdx,8), %xmm0
        subsd   (%rdi,%rdx,8), %xmm0
        movsd   %xmm0, (%rax,%rdx,8)
        movsd   %xmm0, (%rbx,%rdx,8)
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm7
        incq    %rdx
        cmpq    %rcx, %rdx
        jb      .Linit

        movq    0(%rsp), %rbp
.Liter:
        testq   %rbp, %rbp
        jz      .Ldone

        # q = A p
        STENCIL 40(%rsp), 48(%rsp)

        # pAp = p.q
        movq    40(%rsp), %rsi          # p
        movq    48(%rsp), %rdi          # q
        movq    24(%rsp), %rcx
        xorl    %edx, %edx
        xorpd   %xmm1, %xmm1
.Ldot:
        movsd   (%rsi,%rdx,8), %xmm0
        mulsd   (%rdi,%rdx,8), %xmm0
        addsd   %xmm0, %xmm1
        incq    %rdx
        cmpq    %rcx, %rdx
        jb      .Ldot

        movapd  %xmm7, %xmm2
        divsd   %xmm1, %xmm2            # alpha

        # x += alpha p ; r -= alpha q ; rrnew = r.r
        movq    16(%rsp), %rax          # x
        movq    32(%rsp), %rbx          # r
        xorl    %edx, %edx
        xorpd   %xmm3, %xmm3
.Lupd:
        movsd   (%rsi,%rdx,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%rax,%rdx,8), %xmm0
        movsd   %xmm0, (%rax,%rdx,8)
        movsd   (%rdi,%rdx,8), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   (%rbx,%rdx,8), %xmm4
        subsd   %xmm0, %xmm4
        movsd   %xmm4, (%rbx,%rdx,8)
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        incq    %rdx
        cmpq    %rcx, %rdx
        jb      .Lupd

        movapd  %xmm3, %xmm5
        divsd   %xmm7, %xmm5            # beta
        movapd  %xmm3, %xmm7            # rr = rrnew

        # p = r + beta p
        xorl    %edx, %edx
.Lpupd:
        movsd   (%rsi,%rdx,8), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   (%rbx,%rdx,8), %xmm0
        movsd   %xmm0, (%rsi,%rdx,8)
        incq    %rdx
        cmpq    %rcx, %rdx
        jb      .Lpupd

        decq    %rbp
        jmp     .Liter

.Ldone:
        movapd  %xmm7, %xmm0
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   cg, .-cg

        .section .note.GNU-stack,"",@progbits
