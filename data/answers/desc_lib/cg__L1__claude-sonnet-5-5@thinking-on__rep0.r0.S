    .text
    .globl cg
    .type cg, @function
# apply: rdi = src, rsi = dst; uses r12=nx, r13=ny, r14=nz.
# Clobbers rax, rcx, rdx, r8-r11, xmm0, xmm1, xmm3.
apply:
    mov %r13, %r11
    imul %r14, %r11
    mov $0x4018000000000000, %rdx
    movq %rdx, %xmm3
    xor %eax, %eax
    xor %r8d, %r8d
.Li:
    xor %r9d, %r9d
.Lj:
    xor %ecx, %ecx
.Lk:
    movsd (%rdi,%rax,8), %xmm0
    mulsd %xmm3, %xmm0
    test %rcx, %rcx
    jz 1f
    subsd -8(%rdi,%rax,8), %xmm0
1:
    lea 1(%rcx), %rdx
    cmp %r14, %rdx
    jge 2f
    subsd 8(%rdi,%rax,8), %xmm0
2:
    test %r9, %r9
    jz 3f
    mov %rax, %rdx
    sub %r14, %rdx
    subsd (%rdi,%rdx,8), %xmm0
3:
    lea 1(%r9), %rdx
    cmp %r13, %rdx
    jge 4f
    lea (%rax,%r14), %rdx
    subsd (%rdi,%rdx,8), %xmm0
4:
    test %r8, %r8
    jz 5f
    mov %rax, %rdx
    sub %r11, %rdx
    subsd (%rdi,%rdx,8), %xmm0
5:
    lea 1(%r8), %rdx
    cmp %r12, %rdx
    jge 6f
    lea (%rax,%r11), %rdx
    subsd (%rdi,%rdx,8), %xmm0
6:
    movsd %xmm0, (%rsi,%rax,8)
    inc %rax
    inc %rcx
    cmp %r14, %rcx
    jl .Lk
    inc %r9
    cmp %r13, %r9
    jl .Lj
    inc %r8
    cmp %r12, %r8
    jl .Li
    ret

cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov 56(%rsp), %rax          # work
    sub $72, %rsp
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    mov %r9, %rbp
    mov %r12, %r10
    imul %r13, %r10
    imul %r14, %r10
    mov %r10, 0(%rsp)           # N
    mov %rax, 8(%rsp)           # r
    lea (%rax,%r10,8), %rdx
    mov %rdx, 16(%rsp)          # p
    lea (%rdx,%r10,8), %rdx
    mov %rdx, 24(%rsp)          # q
    # q = A(x)
    mov %rbp, %rdi
    mov 24(%rsp), %rsi
    call apply
    mov 8(%rsp), %r8
    mov 16(%rsp), %r9
    mov 24(%rsp), %r10
    mov 0(%rsp), %r11
    xorpd %xmm0, %xmm0
    xor %eax, %eax
.Linit:
    cmp %r11, %rax
    jge .Linitdone
    movsd (%rbx,%rax,8), %xmm1
    subsd (%r10,%rax,8), %xmm1
    movsd %xmm1, (%r8,%rax,8)
    movsd %xmm1, (%r9,%rax,8)
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .Linit
.Linitdone:
    movsd %xmm0, 32(%rsp)
.Liter:
    test %r15, %r15
    jz .Ldone
    mov 16(%rsp), %rdi
    mov 24(%rsp), %rsi
    call apply
    mov 8(%rsp), %r8
    mov 16(%rsp), %r9
    mov 24(%rsp), %r10
    mov 0(%rsp), %r11
    # p.q
    xorpd %xmm0, %xmm0
    xor %eax, %eax
.Lpq:
    cmp %r11, %rax
    jge .Lpqd
    movsd (%r9,%rax,8), %xmm1
    mulsd (%r10,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .Lpq
.Lpqd:
    movsd 32(%rsp), %xmm4
    divsd %xmm0, %xmm4          # alpha
    xorpd %xmm0, %xmm0          # rr_new
    xor %eax, %eax
.Lupd:
    cmp %r11, %rax
    jge .Lupdd
    movsd (%r9,%rax,8), %xmm1
    mulsd %xmm4, %xmm1
    addsd (%rbp,%rax,8), %xmm1
    movsd %xmm1, (%rbp,%rax,8)
    movsd (%r10,%rax,8), %xmm2
    mulsd %xmm4, %xmm2
    movsd (%r8,%rax,8), %xmm1
    subsd %xmm2, %xmm1
    movsd %xmm1, (%r8,%rax,8)
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .Lupd
.Lupdd:
    movsd %xmm0, 40(%rsp)       # rr_new
    divsd 32(%rsp), %xmm0       # beta
    movapd %xmm0, %xmm5
    xor %eax, %eax
.Lpu:
    cmp %r11, %rax
    jge .Lpud
    movsd (%r9,%rax,8), %xmm1
    mulsd %xmm5, %xmm1
    addsd (%r8,%rax,8), %xmm1
    movsd %xmm1, (%r9,%rax,8)
    inc %rax
    jmp .Lpu
.Lpud:
    mov 40(%rsp), %rax
    mov %rax, 32(%rsp)
    dec %r15
    jmp .Liter
.Ldone:
    movsd 32(%rsp), %xmm0
    add $72, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
