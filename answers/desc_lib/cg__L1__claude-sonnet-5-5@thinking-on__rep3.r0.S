    .text
    .globl cg
    .type cg, @function

# Scalar SSE2 stencil: dst = A(src)
# Registers: r10 = linear index, rax = i, rcx = j, r11 = k, r12 = nx,
# r13 = ny, r14 = nz, r15 = ny*nz, rbx = scratch, xmm15 = 6.0
.macro STENCIL src, dst
    xorl %eax, %eax
    xorq %r10, %r10
10:
    xorl %ecx, %ecx
11:
    xorl %r11d, %r11d
12:
    movsd (\src,%r10,8), %xmm0
    mulsd %xmm15, %xmm0
    testq %r11, %r11
    jz 1f
    subsd -8(\src,%r10,8), %xmm0
1:
    leaq 1(%r11), %rbx
    cmpq %r14, %rbx
    jge 2f
    subsd 8(\src,%r10,8), %xmm0
2:
    testq %rcx, %rcx
    jz 3f
    movq %r10, %rbx
    subq %r14, %rbx
    subsd (\src,%rbx,8), %xmm0
3:
    leaq 1(%rcx), %rbx
    cmpq %r13, %rbx
    jge 4f
    leaq (%r10,%r14), %rbx
    subsd (\src,%rbx,8), %xmm0
4:
    testq %rax, %rax
    jz 5f
    movq %r10, %rbx
    subq %r15, %rbx
    subsd (\src,%rbx,8), %xmm0
5:
    leaq 1(%rax), %rbx
    cmpq %r12, %rbx
    jge 6f
    leaq (%r10,%r15), %rbx
    subsd (\src,%rbx,8), %xmm0
6:
    movsd %xmm0, (\dst,%r10,8)
    incq %r10
    incq %r11
    cmpq %r14, %r11
    jl 12b
    incq %rcx
    cmpq %r13, %rcx
    jl 11b
    incq %rax
    cmpq %r12, %rax
    jl 10b
.endm

cg:
    movq 8(%rsp), %r10          # work
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp
    movq %rdi, %r12             # nx
    movq %rsi, %r13             # ny
    movq %rdx, %r14             # nz
    movq %rcx, %rbp             # iters
    movq %r13, %r15
    imulq %r14, %r15            # ny*nz
    movq %r15, %rax
    imulq %r12, %rax            # N
    movq %rax, (%rsp)
    movq %r10, %rdi             # r
    leaq (%r10,%rax,8), %rsi    # p
    leaq (%rsi,%rax,8), %rdx    # q
    movl $6, %eax
    cvtsi2sdq %rax, %xmm15

    STENCIL %r9, %rdi           # r = A(x)

    movq (%rsp), %rax
    xorl %ebx, %ebx
    xorpd %xmm14, %xmm14
20:
    movsd (%r8,%rbx,8), %xmm0
    subsd (%rdi,%rbx,8), %xmm0
    movsd %xmm0, (%rdi,%rbx,8)
    movsd %xmm0, (%rsi,%rbx,8)
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm14
    incq %rbx
    cmpq %rax, %rbx
    jl 20b

30:
    testq %rbp, %rbp
    jz 90f

    STENCIL %rsi, %rdx          # q = A(p)

    movq (%rsp), %rax
    xorl %ebx, %ebx
    xorpd %xmm13, %xmm13
31:
    movsd (%rsi,%rbx,8), %xmm0
    mulsd (%rdx,%rbx,8), %xmm0
    addsd %xmm0, %xmm13
    incq %rbx
    cmpq %rax, %rbx
    jl 31b

    movapd %xmm14, %xmm12
    divsd %xmm13, %xmm12        # alpha

    xorl %ebx, %ebx
    xorpd %xmm11, %xmm11
32:
    movsd (%rsi,%rbx,8), %xmm0
    mulsd %xmm12, %xmm0
    addsd (%r9,%rbx,8), %xmm0
    movsd %xmm0, (%r9,%rbx,8)
    movsd (%rdx,%rbx,8), %xmm1
    mulsd %xmm12, %xmm1
    movsd (%rdi,%rbx,8), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%rdi,%rbx,8)
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm11
    incq %rbx
    cmpq %rax, %rbx
    jl 32b

    movapd %xmm11, %xmm10
    divsd %xmm14, %xmm10        # beta

    xorl %ebx, %ebx
33:
    movsd (%rsi,%rbx,8), %xmm0
    mulsd %xmm10, %xmm0
    addsd (%rdi,%rbx,8), %xmm0
    movsd %xmm0, (%rsi,%rbx,8)
    incq %rbx
    cmpq %rax, %rbx
    jl 33b

    movapd %xmm11, %xmm14
    decq %rbp
    jmp 30b

90:
    movapd %xmm14, %xmm0
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
