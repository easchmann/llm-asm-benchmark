    .text
    .globl cg
    .type cg, @function

# Stack frame offsets (after sub $40)
#   0(%rsp)  nx
#   8(%rsp)  ny
#  16(%rsp)  nx-1
#  24(%rsp)  ny-1
#  32(%rsp)  iters
#
# Registers:
#   r14 = nz, r13 = nz-1, rbp = ny*nz, r15 = n
#   r12 = b, r9 = x, r10 = r, r11 = p, r8 = q
#   xmm15 = 6.0, xmm14 = rr

.macro APPLY S, D
    xorl    %eax, %eax              # i
    xorl    %edi, %edi              # c
1:
    xorl    %ecx, %ecx              # j
2:
    xorl    %edx, %edx              # k
3:
    movsd   (\S,%rdi,8), %xmm0
    mulsd   %xmm15, %xmm0
    testq   %rax, %rax
    jz      4f
    movq    %rdi, %rsi
    subq    %rbp, %rsi
    subsd   (\S,%rsi,8), %xmm0
4:
    cmpq    16(%rsp), %rax
    jge     5f
    leaq    (%rdi,%rbp), %rsi
    subsd   (\S,%rsi,8), %xmm0
5:
    testq   %rcx, %rcx
    jz      6f
    movq    %rdi, %rsi
    subq    %r14, %rsi
    subsd   (\S,%rsi,8), %xmm0
6:
    cmpq    24(%rsp), %rcx
    jge     7f
    leaq    (%rdi,%r14), %rsi
    subsd   (\S,%rsi,8), %xmm0
7:
    testq   %rdx, %rdx
    jz      8f
    subsd   -8(\S,%rdi,8), %xmm0
8:
    cmpq    %r13, %rdx
    jge     9f
    subsd   8(\S,%rdi,8), %xmm0
9:
    movsd   %xmm0, (\D,%rdi,8)
    incq    %rdi
    incq    %rdx
    cmpq    %r14, %rdx
    jl      3b
    incq    %rcx
    cmpq    8(%rsp), %rcx
    jl      2b
    incq    %rax
    cmpq    0(%rsp), %rax
    jl      1b
.endm

cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    56(%rsp), %r10          # work -> r
    subq    $40, %rsp

    movq    %rdi, 0(%rsp)           # nx
    movq    %rsi, 8(%rsp)           # ny
    leaq    -1(%rdi), %rax
    movq    %rax, 16(%rsp)          # nx-1
    leaq    -1(%rsi), %rax
    movq    %rax, 24(%rsp)          # ny-1
    movq    %rcx, 32(%rsp)          # iters

    movq    %rdx, %r14              # nz
    leaq    -1(%rdx), %r13          # nz-1
    movq    %rsi, %rbp
    imulq   %rdx, %rbp              # ny*nz
    movq    %rbp, %r15
    imulq   %rdi, %r15              # n

    movq    %r8, %r12               # b
    leaq    (%r10,%r15,8), %r11     # p
    leaq    (%r11,%r15,8), %r8      # q

    movsd   .Lsix(%rip), %xmm15

    APPLY   %r9, %r8                # q = A x

    # r = b - q; p = r; rr = dot(r,r)
    xorpd   %xmm14, %xmm14
    xorl    %eax, %eax
.Linit:
    movsd   (%r12,%rax,8), %xmm0
    subsd   (%r8,%rax,8), %xmm0
    movsd   %xmm0, (%r10,%rax,8)
    movsd   %xmm0, (%r11,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jl      .Linit

    xorl    %eax, %eax
.Ldot0:
    movsd   (%r10,%rax,8), %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm14
    incq    %rax
    cmpq    %r15, %rax
    jl      .Ldot0

    xorl    %ebx, %ebx              # it
    cmpq    32(%rsp), %rbx
    jge     .Ldone

.Liter:
    APPLY   %r11, %r8               # q = A p

    # pq = dot(p,q)
    xorpd   %xmm1, %xmm1
    xorl    %eax, %eax
.Ldot1:
    movsd   (%r11,%rax,8), %xmm0
    mulsd   (%r8,%rax,8), %xmm0
    addsd   %xmm0, %xmm1
    incq    %rax
    cmpq    %r15, %rax
    jl      .Ldot1

    movapd  %xmm14, %xmm2
    divsd   %xmm1, %xmm2            # alpha

    xorl    %eax, %eax
.Lupd:
    movsd   (%r11,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%r9,%rax,8), %xmm3
    addsd   %xmm0, %xmm3
    movsd   %xmm3, (%r9,%rax,8)
    movsd   (%r8,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%r10,%rax,8), %xmm3
    subsd   %xmm0, %xmm3
    movsd   %xmm3, (%r10,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lupd

    # rr_new = dot(r,r)
    xorpd   %xmm3, %xmm3
    xorl    %eax, %eax
.Ldot2:
    movsd   (%r10,%rax,8), %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm3
    incq    %rax
    cmpq    %r15, %rax
    jl      .Ldot2

    movapd  %xmm3, %xmm4
    divsd   %xmm14, %xmm4           # beta
    movapd  %xmm3, %xmm14           # rr = rr_new

    xorl    %eax, %eax
.Lpupd:
    movsd   (%r11,%rax,8), %xmm0
    mulsd   %xmm4, %xmm0
    movsd   (%r10,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lpupd

    incq    %rbx
    cmpq    32(%rsp), %rbx
    jl      .Liter

.Ldone:
    movapd  %xmm14, %xmm0
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size cg, .-cg

    .section .rodata
    .align 8
.Lsix:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
