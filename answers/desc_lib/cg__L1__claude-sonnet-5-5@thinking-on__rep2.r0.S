    .text
    .globl cg
    .type cg, @function

# STENCIL src, dst: dst = A(src) over the grid.
# Expects rdi=nx, rsi=ny, rdx=nz, r14=ny*nz, xmm7=6.0
# Clobbers rax, rbx, rcx, r10, r11, xmm0
    .macro STENCIL S, D
    xor %ebx, %ebx
    xor %r10d, %r10d
9:
    xor %r11d, %r11d
8:
    xor %eax, %eax
7:
    movsd (\S,%rbx,8), %xmm0
    mulsd %xmm7, %xmm0
    test %r10, %r10
    jz 1f
    mov %rbx, %rcx
    sub %r14, %rcx
    subsd (\S,%rcx,8), %xmm0
1:
    lea 1(%r10), %rcx
    cmp %rdi, %rcx
    jge 2f
    lea (%rbx,%r14), %rcx
    subsd (\S,%rcx,8), %xmm0
2:
    test %r11, %r11
    jz 3f
    mov %rbx, %rcx
    sub %rdx, %rcx
    subsd (\S,%rcx,8), %xmm0
3:
    lea 1(%r11), %rcx
    cmp %rsi, %rcx
    jge 4f
    lea (%rbx,%rdx), %rcx
    subsd (\S,%rcx,8), %xmm0
4:
    test %rax, %rax
    jz 5f
    subsd -8(\S,%rbx,8), %xmm0
5:
    lea 1(%rax), %rcx
    cmp %rdx, %rcx
    jge 6f
    subsd 8(\S,%rbx,8), %xmm0
6:
    movsd %xmm0, (\D,%rbx,8)
    inc %rbx
    inc %rax
    cmp %rdx, %rax
    jl 7b
    inc %r11
    cmp %rsi, %r11
    jl 8b
    inc %r10
    cmp %rdi, %r10
    jl 9b
    .endm

cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov 56(%rsp), %rax          # work
    sub $16, %rsp               # (%rsp)=iters, 8(%rsp)=rr
    mov %rcx, (%rsp)
    mov %rsi, %r14
    imul %rdx, %r14             # sx = ny*nz
    mov %r14, %r15
    imul %rdi, %r15             # N
    mov %rax, %r13              # r
    lea (%rax,%r15,8), %r12     # p
    lea (%r12,%r15,8), %rbp     # q
    mov $6, %eax
    cvtsi2sd %rax, %xmm7

    STENCIL %r9, %rbp

    xor %ecx, %ecx
    xorpd %xmm1, %xmm1
10:
    movsd (%r8,%rcx,8), %xmm0
    subsd (%rbp,%rcx,8), %xmm0
    movsd %xmm0, (%r13,%rcx,8)
    movsd %xmm0, (%r12,%rcx,8)
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm1
    inc %rcx
    cmp %r15, %rcx
    jl 10b
    movsd %xmm1, 8(%rsp)

20:
    cmpq $0, (%rsp)
    jle 90f

    STENCIL %r12, %rbp

    # pq = p.q
    xor %ecx, %ecx
    xorpd %xmm2, %xmm2
21:
    movsd (%r12,%rcx,8), %xmm0
    mulsd (%rbp,%rcx,8), %xmm0
    addsd %xmm0, %xmm2
    inc %rcx
    cmp %r15, %rcx
    jl 21b
    movsd 8(%rsp), %xmm3
    divsd %xmm2, %xmm3          # alpha
    # x += alpha p ; r -= alpha q ; rr_new
    xor %ecx, %ecx
    xorpd %xmm1, %xmm1
22:
    movsd (%r12,%rcx,8), %xmm0
    mulsd %xmm3, %xmm0
    addsd (%r9,%rcx,8), %xmm0
    movsd %xmm0, (%r9,%rcx,8)
    movsd (%rbp,%rcx,8), %xmm0
    mulsd %xmm3, %xmm0
    movsd (%r13,%rcx,8), %xmm4
    subsd %xmm0, %xmm4
    movsd %xmm4, (%r13,%rcx,8)
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm1
    inc %rcx
    cmp %r15, %rcx
    jl 22b
    movapd %xmm1, %xmm5
    divsd 8(%rsp), %xmm5        # beta
    movsd %xmm1, 8(%rsp)
    # p = r + beta p
    xor %ecx, %ecx
23:
    movsd (%r12,%rcx,8), %xmm0
    mulsd %xmm5, %xmm0
    addsd (%r13,%rcx,8), %xmm0
    movsd %xmm0, (%r12,%rcx,8)
    inc %rcx
    cmp %r15, %rcx
    jl 23b
    decq (%rsp)
    jmp 20b

90:
    movsd 8(%rsp), %xmm0
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
