# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
        .text

# STENCIL src, dst : dst <- A(src)
# uses rdi=nx, rsi=ny, rdx=nz, rbp=ny*nz, xmm15=6.0
# clobbers rax, rcx, r8, r10, r11, xmm0
.macro STENCIL src, dst
        xorl    %eax, %eax              # i
        xorl    %r11d, %r11d            # idx
.Lsi\@:
        xorl    %ecx, %ecx              # j
.Lsj\@:
        xorl    %r10d, %r10d            # k
.Lsk\@:
        movsd   (\src,%r11,8), %xmm0
        mulsd   %xmm15, %xmm0
        # i-1
        testq   %rax, %rax
        jz      1f
        movq    %r11, %r8
        subq    %rbp, %r8
        subsd   (\src,%r8,8), %xmm0
1:
        # i+1
        leaq    1(%rax), %r8
        cmpq    %rdi, %r8
        jge     2f
        leaq    (%r11,%rbp), %r8
        subsd   (\src,%r8,8), %xmm0
2:
        # j-1
        testq   %rcx, %rcx
        jz      3f
        movq    %r11, %r8
        subq    %rdx, %r8
        subsd   (\src,%r8,8), %xmm0
3:
        # j+1
        leaq    1(%rcx), %r8
        cmpq    %rsi, %r8
        jge     4f
        leaq    (%r11,%rdx), %r8
        subsd   (\src,%r8,8), %xmm0
4:
        # k-1
        testq   %r10, %r10
        jz      5f
        subsd   -8(\src,%r11,8), %xmm0
5:
        # k+1
        leaq    1(%r10), %r8
        cmpq    %rdx, %r8
        jge     6f
        subsd   8(\src,%r11,8), %xmm0
6:
        movsd   %xmm0, (\dst,%r11,8)
        incq    %r11
        incq    %r10
        cmpq    %rdx, %r10
        jl      .Lsk\@
        incq    %rcx
        cmpq    %rsi, %rcx
        jl      .Lsj\@
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lsi\@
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

        movq    56(%rsp), %r12          # r = work
        movq    %rdi, %rax
        imulq   %rsi, %rax
        imulq   %rdx, %rax
        movq    %rax, %r15              # N
        movq    %rsi, %rbp
        imulq   %rdx, %rbp              # plane = ny*nz
        leaq    (%r12,%r15,8), %r13     # p = work + N
        movq    %rcx, %rbx              # iters
        movq    %r8, %r14               # temporarily b

        movabsq $0x4018000000000000, %rax   # 6.0
        movq    %rax, %xmm15

        # r <- A(x)
        STENCIL %r9, %r12

        # r <- b - r ; p <- r ; rr <- r.r
        xorpd   %xmm14, %xmm14
        xorl    %r11d, %r11d
.Linit:
        movsd   (%r14,%r11,8), %xmm0
        subsd   (%r12,%r11,8), %xmm0
        movsd   %xmm0, (%r12,%r11,8)
        movsd   %xmm0, (%r13,%r11,8)
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm14
        incq    %r11
        cmpq    %r15, %r11
        jl      .Linit

        leaq    (%r13,%r15,8), %r14     # q = work + 2N

        testq   %rbx, %rbx
        jle     .Ldone

.Liter:
        # q <- A(p)
        STENCIL %r13, %r14

        # pq = p.q
        xorpd   %xmm1, %xmm1
        xorl    %r11d, %r11d
.Ldot:
        movsd   (%r13,%r11,8), %xmm0
        mulsd   (%r14,%r11,8), %xmm0
        addsd   %xmm0, %xmm1
        incq    %r11
        cmpq    %r15, %r11
        jl      .Ldot

        movapd  %xmm14, %xmm2
        divsd   %xmm1, %xmm2            # alpha

        # x += alpha*p ; r -= alpha*q ; rrnew = r.r
        xorpd   %xmm3, %xmm3
        xorl    %r11d, %r11d
.Lupd:
        movsd   (%r13,%r11,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%r9,%r11,8), %xmm0
        movsd   %xmm0, (%r9,%r11,8)
        movsd   (%r14,%r11,8), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   (%r12,%r11,8), %xmm4
        subsd   %xmm0, %xmm4
        movsd   %xmm4, (%r12,%r11,8)
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        incq    %r11
        cmpq    %r15, %r11
        jl      .Lupd

        movapd  %xmm3, %xmm5
        divsd   %xmm14, %xmm5           # beta = rrnew/rr

        # p <- r + beta*p
        xorl    %r11d, %r11d
.Lpup:
        movsd   (%r13,%r11,8), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   (%r12,%r11,8), %xmm0
        movsd   %xmm0, (%r13,%r11,8)
        incq    %r11
        cmpq    %r15, %r11
        jl      .Lpup

        movapd  %xmm3, %xmm14           # rr <- rrnew
        decq    %rbx
        jnz     .Liter

.Ldone:
        movapd  %xmm14, %xmm0
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   cg, .-cg

        .section .note.GNU-stack,"",@progbits
