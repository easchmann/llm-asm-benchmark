.text
.globl sort8
sort8:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r13          # n
    movq %rsi, %r12          # a

    xorl %ebx, %ebx          # i = 0

.Lloop:
    cmpq %r13, %rbx
    jge .Lend

    # pointer to current chunk: a + i*8
    movq %r12, %rax
    leaq (%rax,%rbx,8), %rax

    # load 8 longs
    movq 0(%rax), %rcx       # v0
    movq 8(%rax), %rdx       # v1
    movq 16(%rax), %rsi      # v2
    movq 24(%rax), %rdi      # v3
    movq 32(%rax), %r8       # v4
    movq 40(%rax), %r9       # v5
    movq 48(%rax), %r10      # v6
    movq 56(%rax), %r11      # v7

    # macro: if lo > hi, swap
    .macro cmpswap lo, hi
        cmpq \hi, \lo
        jle .Lskip\@
        movq \lo, %r14
        movq \hi, \lo
        movq %r14, \hi
    .Lskip\@:
    .endm

    # --- sorting network (19 compare-exchanges) ---
    # (0,1)
    cmpswap %rcx, %rdx
    # (2,3)
    cmpswap %rsi, %rdi
    # (4,5)
    cmpswap %r8, %r9
    # (6,7)
    cmpswap %r10, %r11

    # (0,2)
    cmpswap %rcx, %rsi
    # (1,3)
    cmpswap %rdx, %rdi
    # (4,6)
    cmpswap %r8, %r10
    # (5,7)
    cmpswap %r9, %r11

    # (1,2)
    cmpswap %rdx, %rsi
    # (5,6)
    cmpswap %r9, %r10

    # (0,4)
    cmpswap %rcx, %r8
    # (3,7)
    cmpswap %rdi, %r11
    # (1,5)
    cmpswap %rdx, %r9
    # (2,6)
    cmpswap %rsi, %r10

    # (1,4)
    cmpswap %rdx, %r8
    # (3,6)
    cmpswap %rdi, %r10
    # (2,4)
    cmpswap %rsi, %r8
    # (3,5)
    cmpswap %rdi, %r9
    # (3,4)
    cmpswap %rdi, %r8

    # store sorted chunk back
    movq %rcx, 0(%rax)
    movq %rdx, 8(%rax)
    movq %rsi, 16(%rax)
    movq %rdi, 24(%rax)
    movq %r8, 32(%rax)
    movq %r9, 40(%rax)
    movq %r10, 48(%rax)
    movq %r11, 56(%rax)

    addq $8, %rbx
    jmp .Lloop

.Lend:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
