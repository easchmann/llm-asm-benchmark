    .text
    .globl cg
    .type cg, @function

# applyA: rdi = u, rsi = v (v = A u)
# uses r12 = nx, r13 = ny, r14 = nz; clobbers rax, rcx, rdx, r8-r11, xmm0
applyA:
    mov %r13, %r8
    imul %r14, %r8              # r8 = ny*nz
    xor %r9d, %r9d              # i
.Li:
    xor %r10d, %r10d            # j
.Lj:
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r14, %rax
    lea (%rdi,%rax,8), %rcx
    lea (%rsi,%rax,8), %rdx
    xor %r11d, %r11d            # k
.Lk:
    movsd (%rcx), %xmm0
    mulsd .LC6(%rip), %xmm0
    test %r11, %r11
    jz 1f
    subsd -8(%rcx), %xmm0
1:
    lea 1(%r11), %rax
    cmp %r14, %rax
    jge 2f
    subsd 8(%rcx), %xmm0
2:
    test %r10, %r10
    jz 3f
    mov %r14, %rax
    neg %rax
    subsd (%rcx,%rax,8), %xmm0
3:
    lea 1(%r10), %rax
    cmp %r13, %rax
    jge 4f
    subsd (%rcx,%r14,8), %xmm0
4:
    test %r9, %r9
    jz 5f
    mov %r8, %rax
    neg %rax
    subsd (%rcx,%rax,8), %xmm0
5:
    lea 1(%r9), %rax
    cmp %r12, %rax
    jge 6f
    subsd (%rcx,%r8,8), %xmm0
6:
    movsd %xmm0, (%rdx)
    add $8, %rcx
    add $8, %rdx
    inc %r11
    cmp %r14, %r11
    jl .Lk
    inc %r10
    cmp %r13, %r10
    jl .Lj
    inc %r9
    cmp %r12, %r9
    jl .Li
    ret

cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $56, %rsp
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %r12, %r15
    imul %r13, %r15
    imul %r14, %r15             # N
    mov %r8, 0(%rsp)            # b
    mov %r9, 8(%rsp)            # x
    mov %rcx, 24(%rsp)          # iters
    mov 112(%rsp), %rbx         # work -> r
    mov %r15, %rax
    shl $3, %rax
    lea (%rbx,%rax), %rbp       # p
    lea (%rbp,%rax), %rcx
    mov %rcx, 16(%rsp)          # Ap

    mov 8(%rsp), %rdi
    mov 16(%rsp), %rsi
    call applyA

    mov 0(%rsp), %rdx
    mov 16(%rsp), %rsi
    xorpd %xmm1, %xmm1
    xor %eax, %eax
1:
    movsd (%rdx,%rax,8), %xmm0
    subsd (%rsi,%rax,8), %xmm0
    movsd %xmm0, (%rbx,%rax,8)
    movsd %xmm0, (%rbp,%rax,8)
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm1
    inc %rax
    cmp %r15, %rax
    jl 1b
    movsd %xmm1, 32(%rsp)

.Liter:
    cmpq $0, 24(%rsp)
    jle .Ldone
    mov %rbp, %rdi
    mov 16(%rsp), %rsi
    call applyA

    mov 16(%rsp), %rsi
    xorpd %xmm1, %xmm1
    xor %eax, %eax
1:
    movsd (%rbp,%rax,8), %xmm0
    mulsd (%rsi,%rax,8), %xmm0
    addsd %xmm0, %xmm1
    inc %rax
    cmp %r15, %rax
    jl 1b
    movsd 32(%rsp), %xmm3
    divsd %xmm1, %xmm3          # alpha

    mov 8(%rsp), %rdx
    xorpd %xmm1, %xmm1
    xor %eax, %eax
1:
    movsd (%rbp,%rax,8), %xmm0
    mulsd %xmm3, %xmm0
    addsd (%rdx,%rax,8), %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    movsd (%rsi,%rax,8), %xmm0
    mulsd %xmm3, %xmm0
    movsd (%rbx,%rax,8), %xmm2
    subsd %xmm0, %xmm2
    movsd %xmm2, (%rbx,%rax,8)
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    inc %rax
    cmp %r15, %rax
    jl 1b

    movsd %xmm1, %xmm4
    divsd 32(%rsp), %xmm4       # beta
    movsd %xmm1, 32(%rsp)

    xor %eax, %eax
1:
    movsd (%rbp,%rax,8), %xmm0
    mulsd %xmm4, %xmm0
    addsd (%rbx,%rax,8), %xmm0
    movsd %xmm0, (%rbp,%rax,8)
    inc %rax
    cmp %r15, %rax
    jl 1b

    decq 24(%rsp)
    jmp .Liter

.Ldone:
    movsd 32(%rsp), %xmm0
    add $56, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size cg, .-cg

    .section .rodata
    .align 8
.LC6:
    .quad 0x4018000000000000
    .section .note.GNU-stack,"",@progbits
