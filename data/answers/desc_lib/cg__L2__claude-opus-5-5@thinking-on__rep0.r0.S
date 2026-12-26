        .text
        .globl  cg
        .type   cg, @function

# Stack frame (after sub $80,%rsp):
#   0(%rsp)  nx
#   8(%rsp)  ny
#  16(%rsp)  nz
#  24(%rsp)  ny*nz*8  (byte stride in i)
#  32(%rsp)  nz*8     (byte stride in j)
#  48(%rsp)  nx-1
#  56(%rsp)  ny-1
#  64(%rsp)  nz-1
#
# MATVEC: q(%r13) = A * src(%rbx)
# clobbers rax, rbp, rcx, rdx, rsi, rdi, xmm0 ; xmm15 = 6.0

        .macro MATVEC
        xorl    %edx, %edx              # idx
        xorl    %edi, %edi              # i
1:
        xorl    %esi, %esi              # j
2:
        xorl    %ecx, %ecx              # k
3:
        leaq    (%rbx,%rdx,8), %rax
        movsd   (%rax), %xmm0
        mulsd   %xmm15, %xmm0
        testq   %rdi, %rdi
        jz      4f
        movq    %rax, %rbp
        subq    24(%rsp), %rbp
        subsd   (%rbp), %xmm0
4:
        cmpq    48(%rsp), %rdi
        jae     5f
        movq    %rax, %rbp
        addq    24(%rsp), %rbp
        subsd   (%rbp), %xmm0
5:
        testq   %rsi, %rsi
        jz      6f
        movq    %rax, %rbp
        subq    32(%rsp), %rbp
        subsd   (%rbp), %xmm0
6:
        cmpq    56(%rsp), %rsi
        jae     7f
        movq    %rax, %rbp
        addq    32(%rsp), %rbp
        subsd   (%rbp), %xmm0
7:
        testq   %rcx, %rcx
        jz      8f
        subsd   -8(%rax), %xmm0
8:
        cmpq    64(%rsp), %rcx
        jae     9f
        subsd   8(%rax), %xmm0
9:
        movsd   %xmm0, (%r13,%rdx,8)
        incq    %rdx
        incq    %rcx
        cmpq    16(%rsp), %rcx
        jb      3b
        incq    %rsi
        cmpq    8(%rsp), %rsi
        jb      2b
        incq    %rdi
        cmpq    0(%rsp), %rdi
        jb      1b
        .endm

cg:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        movq    56(%rsp), %r10          # work
        subq    $80, %rsp

        movq    %rdi, 0(%rsp)
        movq    %rsi, 8(%rsp)
        movq    %rdx, 16(%rsp)
        movq    %rsi, %rax
        imulq   %rdx, %rax              # ny*nz
        movq    %rax, %r14
        imulq   %rdi, %r14              # N
        shlq    $3, %rax
        movq    %rax, 24(%rsp)
        leaq    (,%rdx,8), %rax
        movq    %rax, 32(%rsp)
        leaq    -1(%rdi), %rax
        movq    %rax, 48(%rsp)
        leaq    -1(%rsi), %rax
        movq    %rax, 56(%rsp)
        leaq    -1(%rdx), %rax
        movq    %rax, 64(%rsp)

        movq    %rcx, %r15              # iters
        leaq    (%r10,%r14,8), %r11     # p
        leaq    (%r11,%r14,8), %r13     # q

        movabsq $0x4018000000000000, %rax   # 6.0
        movq    %rax, %xmm15

        # q = A x
        movq    %r9, %rbx
        MATVEC

        # r = b - q ; p = r ; rr = r.r
        xorpd   %xmm14, %xmm14
        xorl    %edx, %edx
.Linit:
        movsd   (%r8,%rdx,8), %xmm0
        subsd   (%r13,%rdx,8), %xmm0
        movsd   %xmm0, (%r10,%rdx,8)
        movsd   %xmm0, (%r11,%rdx,8)
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm14
        incq    %rdx
        cmpq    %r14, %rdx
        jb      .Linit

        testq   %r15, %r15
        jz      .Ldone

.Liter:
        # q = A p
        movq    %r11, %rbx
        MATVEC

        # pAp
        xorpd   %xmm1, %xmm1
        xorl    %edx, %edx
.Ldot:
        movsd   (%r11,%rdx,8), %xmm0
        mulsd   (%r13,%rdx,8), %xmm0
        addsd   %xmm0, %xmm1
        incq    %rdx
        cmpq    %r14, %rdx
        jb      .Ldot

        movapd  %xmm14, %xmm2
        divsd   %xmm1, %xmm2            # alpha

        # x += alpha p ; r -= alpha q ; rrnew
        xorpd   %xmm3, %xmm3
        xorl    %edx, %edx
.Lupd:
        movsd   (%r11,%rdx,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%r9,%rdx,8), %xmm0
        movsd   %xmm0, (%r9,%rdx,8)
        movsd   (%r13,%rdx,8), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   (%r10,%rdx,8), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, (%r10,%rdx,8)
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm3
        incq    %rdx
        cmpq    %r14, %rdx
        jb      .Lupd

        movapd  %xmm3, %xmm4
        divsd   %xmm14, %xmm4           # beta
        movapd  %xmm3, %xmm14           # rr = rrnew

        # p = r + beta p
        xorl    %edx, %edx
.Lpupd:
        movsd   (%r11,%rdx,8), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   (%r10,%rdx,8), %xmm0
        movsd   %xmm0, (%r11,%rdx,8)
        incq    %rdx
        cmpq    %r14, %rdx
        jb      .Lpupd

        decq    %r15
        jnz     .Liter

.Ldone:
        movapd  %xmm14, %xmm0
        addq    $80, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   cg, .-cg

        .section .note.GNU-stack,"",@progbits
