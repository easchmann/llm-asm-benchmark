# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# Register use inside the main body:
#   r8  = ny*nz*8   (i-stride in bytes)
#   r9  = nz*8      (j-stride in bytes)
#   r12 = nx-1, r13 = ny-1, r14 = nz-1
#   rbx = n
#   r15 = iteration counter
#   xmm6 = rr, xmm7 = 6.0
# Stack frame (after pushes and sub $64):
#   0(%rsp) b, 8 x, 16 r, 24 p, 32 q, 40 iters

        .text

# APPLY: u in %rsi, v in %rdi. Clobbers rax, rcx, r10, r11, rsi, rdi, xmm0.
.macro APPLY
        xorl    %r10d, %r10d
.Li\@:
        xorl    %r11d, %r11d
.Lj\@:
        xorl    %ecx, %ecx
.Lk\@:
        movsd   (%rsi), %xmm0
        mulsd   %xmm7, %xmm0
        testq   %r10, %r10
        jz      .Ls1\@
        movq    %rsi, %rax
        subq    %r8, %rax
        subsd   (%rax), %xmm0
.Ls1\@:
        cmpq    %r12, %r10
        jae     .Ls2\@
        subsd   (%rsi,%r8), %xmm0
.Ls2\@:
        testq   %r11, %r11
        jz      .Ls3\@
        movq    %rsi, %rax
        subq    %r9, %rax
        subsd   (%rax), %xmm0
.Ls3\@:
        cmpq    %r13, %r11
        jae     .Ls4\@
        subsd   (%rsi,%r9), %xmm0
.Ls4\@:
        testq   %rcx, %rcx
        jz      .Ls5\@
        subsd   -8(%rsi), %xmm0
.Ls5\@:
        cmpq    %r14, %rcx
        jae     .Ls6\@
        subsd   8(%rsi), %xmm0
.Ls6\@:
        movsd   %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        incq    %rcx
        cmpq    %r14, %rcx
        jbe     .Lk\@
        incq    %r11
        cmpq    %r13, %r11
        jbe     .Lj\@
        incq    %r10
        cmpq    %r12, %r10
        jbe     .Li\@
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
        subq    $64, %rsp

        movq    %r8, 0(%rsp)            # b
        movq    %r9, 8(%rsp)            # x
        movq    %rcx, 40(%rsp)          # iters
        movq    120(%rsp), %rax         # work
        movq    %rax, 16(%rsp)          # r = work

        movq    %rdi, %rbx
        imulq   %rsi, %rbx
        imulq   %rdx, %rbx              # n

        leaq    (%rax,%rbx,8), %r10
        movq    %r10, 24(%rsp)          # p = work + n
        leaq    (%r10,%rbx,8), %r10
        movq    %r10, 32(%rsp)          # q = work + 2n

        movq    %rsi, %r8
        imulq   %rdx, %r8
        shlq    $3, %r8                 # ny*nz*8
        leaq    0(,%rdx,8), %r9         # nz*8

        leaq    -1(%rdi), %r12
        leaq    -1(%rsi), %r13
        leaq    -1(%rdx), %r14

        movsd   .LC6(%rip), %xmm7

        # q = A x
        movq    8(%rsp), %rsi
        movq    32(%rsp), %rdi
        APPLY

        # r = b - q ; p = r
        movq    0(%rsp), %rax
        movq    32(%rsp), %rcx
        movq    16(%rsp), %rdx
        movq    24(%rsp), %rsi
        xorl    %r10d, %r10d
.Linit:
        movsd   (%rax,%r10,8), %xmm0
        subsd   (%rcx,%r10,8), %xmm0
        movsd   %xmm0, (%rdx,%r10,8)
        movsd   %xmm0, (%rsi,%r10,8)
        incq    %r10
        cmpq    %rbx, %r10
        jb      .Linit

        # rr = dot(r, r)
        xorpd   %xmm6, %xmm6
        xorl    %r10d, %r10d
.Ldot0:
        movsd   (%rdx,%r10,8), %xmm0
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm6
        incq    %r10
        cmpq    %rbx, %r10
        jb      .Ldot0

        xorl    %r15d, %r15d
        cmpq    40(%rsp), %r15
        jge     .Ldone

.Liter:
        # q = A p
        movq    24(%rsp), %rsi
        movq    32(%rsp), %rdi
        APPLY

        # pq = dot(p, q)
        movq    24(%rsp), %rsi          # p
        movq    32(%rsp), %rcx          # q
        xorpd   %xmm1, %xmm1
        xorl    %r10d, %r10d
.Ldot1:
        movsd   (%rsi,%r10,8), %xmm0
        mulsd   (%rcx,%r10,8), %xmm0
        addsd   %xmm0, %xmm1
        incq    %r10
        cmpq    %rbx, %r10
        jb      .Ldot1

        movapd  %xmm6, %xmm2
        divsd   %xmm1, %xmm2            # alpha

        # x += alpha p ; r -= alpha q
        movq    8(%rsp), %rax           # x
        movq    16(%rsp), %rdx          # r
        xorl    %r10d, %r10d
.Lupd:
        movsd   (%rsi,%r10,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%rax,%r10,8), %xmm0
        movsd   %xmm0, (%rax,%r10,8)
        movsd   (%rcx,%r10,8), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   (%rdx,%r10,8), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdx,%r10,8)
        incq    %r10
        cmpq    %rbx, %r10
        jb      .Lupd

        # rr_new = dot(r, r)
        xorpd   %xmm3, %xmm3
        xorl    %r10d, %r10d
.Ldot2:
        movsd   (%rdx,%r10,8), %xmm0
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm3
        incq    %r10
        cmpq    %rbx, %r10
        jb      .Ldot2

        movapd  %xmm3, %xmm4
        divsd   %xmm6, %xmm4            # beta
        movapd  %xmm3, %xmm6            # rr = rr_new

        # p = r + beta p
        xorl    %r10d, %r10d
.Lpupd:
        movsd   (%rsi,%r10,8), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   (%rdx,%r10,8), %xmm0
        movsd   %xmm0, (%rsi,%r10,8)
        incq    %r10
        cmpq    %rbx, %r10
        jb      .Lpupd

        incq    %r15
        cmpq    40(%rsp), %r15
        jl      .Liter

.Ldone:
        movapd  %xmm6, %xmm0
        addq    $64, %rsp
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
