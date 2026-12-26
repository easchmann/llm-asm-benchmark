        .text
        .section .rodata
        .align 8
.LSIX:  .double 6.0
        .text

# locals
#  0(%rsp) nx-1, 8 ny-1, 16 nz-1, 24 b, 32 x, 40 iters, 48 n

.macro APPLY ureg, vreg
        movq    \ureg, %rcx
        movq    \vreg, %r15
        subq    \ureg, %r15
        xorl    %eax, %eax
.Li\@:
        xorl    %ebx, %ebx
.Lj\@:
        xorl    %ebp, %ebp
.Lk\@:
        movsd   (%rcx), %xmm0
        mulsd   .LSIX(%rip), %xmm0
        testq   %rax, %rax
        jz      1f
        subsd   (%rcx,%r9), %xmm0
1:
        cmpq    0(%rsp), %rax
        jge     2f
        subsd   (%rcx,%r8), %xmm0
2:
        testq   %rbx, %rbx
        jz      3f
        subsd   (%rcx,%r11), %xmm0
3:
        cmpq    8(%rsp), %rbx
        jge     4f
        subsd   (%rcx,%r10), %xmm0
4:
        testq   %rbp, %rbp
        jz      5f
        subsd   -8(%rcx), %xmm0
5:
        cmpq    16(%rsp), %rbp
        jge     6f
        subsd   8(%rcx), %xmm0
6:
        movsd   %xmm0, (%rcx,%r15)
        addq    $8, %rcx
        incq    %rbp
        cmpq    %rdx, %rbp
        jl      .Lk\@
        incq    %rbx
        cmpq    %rsi, %rbx
        jl      .Lj\@
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Li\@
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

        leaq    -1(%rdi), %rax
        movq    %rax, 0(%rsp)
        leaq    -1(%rsi), %rax
        movq    %rax, 8(%rsp)
        leaq    -1(%rdx), %rax
        movq    %rax, 16(%rsp)
        movq    %r8, 24(%rsp)
        movq    %r9, 32(%rsp)
        movq    %rcx, 40(%rsp)

        movq    %rdi, %rax
        imulq   %rsi, %rax
        imulq   %rdx, %rax
        movq    %rax, 48(%rsp)          # n

        movq    %rsi, %r8
        imulq   %rdx, %r8
        shlq    $3, %r8                 # +plane bytes
        movq    %r8, %r9
        negq    %r9                     # -plane bytes
        leaq    0(,%rdx,8), %r10        # +nz bytes
        movq    %r10, %r11
        negq    %r11                    # -nz bytes

        movq    112(%rsp), %r12         # r = work
        leaq    (%r12,%rax,8), %r13     # p
        leaq    (%r13,%rax,8), %r14     # q

        movq    32(%rsp), %rax
        APPLY   %rax, %r14              # q = A x

        # r = b - q ; p = r
        movq    24(%rsp), %rax
        movq    48(%rsp), %rbx
        xorl    %ecx, %ecx
.Linit:
        movsd   (%rax,%rcx,8), %xmm0
        subsd   (%r14,%rcx,8), %xmm0
        movsd   %xmm0, (%r12,%rcx,8)
        movsd   %xmm0, (%r13,%rcx,8)
        incq    %rcx
        cmpq    %rbx, %rcx
        jl      .Linit

        # rr = dot(r,r)
        pxor    %xmm6, %xmm6
        xorl    %ecx, %ecx
.Ldot0:
        movsd   (%r12,%rcx,8), %xmm0
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm6
        incq    %rcx
        cmpq    %rbx, %rcx
        jl      .Ldot0

        cmpq    $0, 40(%rsp)
        jle     .Ldone

.Liter:
        APPLY   %r13, %r14              # q = A p

        movq    48(%rsp), %rbx
        # dot(p,q)
        pxor    %xmm1, %xmm1
        xorl    %ecx, %ecx
.Ldot1:
        movsd   (%r13,%rcx,8), %xmm0
        mulsd   (%r14,%rcx,8), %xmm0
        addsd   %xmm0, %xmm1
        incq    %rcx
        cmpq    %rbx, %rcx
        jl      .Ldot1

        movapd  %xmm6, %xmm2
        divsd   %xmm1, %xmm2            # alpha

        movq    32(%rsp), %rbp          # x
        xorl    %ecx, %ecx
.Lupd:
        movsd   (%r13,%rcx,8), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   (%rbp,%rcx,8), %xmm4
        addsd   %xmm3, %xmm4
        movsd   %xmm4, (%rbp,%rcx,8)
        movsd   (%r14,%rcx,8), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   (%r12,%rcx,8), %xmm4
        subsd   %xmm3, %xmm4
        movsd   %xmm4, (%r12,%rcx,8)
        incq    %rcx
        cmpq    %rbx, %rcx
        jl      .Lupd

        # rr_new
        pxor    %xmm1, %xmm1
        xorl    %ecx, %ecx
.Ldot2:
        movsd   (%r12,%rcx,8), %xmm0
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm1
        incq    %rcx
        cmpq    %rbx, %rcx
        jl      .Ldot2

        movapd  %xmm1, %xmm2
        divsd   %xmm6, %xmm2            # beta
        movapd  %xmm1, %xmm6            # rr = rr_new

        xorl    %ecx, %ecx
.Lpupd:
        movsd   (%r13,%rcx,8), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   (%r12,%rcx,8), %xmm4
        addsd   %xmm3, %xmm4
        movsd   %xmm4, (%r13,%rcx,8)
        incq    %rcx
        cmpq    %rbx, %rcx
        jl      .Lpupd

        decq    40(%rsp)
        jnz     .Liter

.Ldone:
        movapd  %xmm6, %xmm0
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
