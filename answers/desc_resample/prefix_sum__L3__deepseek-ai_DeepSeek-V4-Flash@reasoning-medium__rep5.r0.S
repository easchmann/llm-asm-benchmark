.text
.globl prefix_sum
prefix_sum:
    movq %rdi, %rcx          # n
    xorl %eax, %eax          # sum = 0
    xorl %r8d, %r8d          # i = 0

    cmpq $4, %rcx
    jb  .Lscalar_start       # if n < 4, skip block loop

    movq %rcx, %r9
    subq $4, %r9             # r9 = n - 4, maximum starting index for a block

.Lblock_loop:
    # process four elements starting at a[i], out[i]
    movq (%rsi,%r8,8), %r10
    addq %r10, %rax
    movq %rax, (%rdx,%r8,8)

    movq 8(%rsi,%r8,8), %r10
    addq %r10, %rax
    movq %rax, 8(%rdx,%r8,8)

    movq 16(%rsi,%r8,8), %r10
    addq %r10, %rax
    movq %rax, 16(%rdx,%r8,8)

    movq 24(%rsi,%r8,8), %r10
    addq %r10, %rax
    movq %rax, 24(%rdx,%r8,8)

    addq $4, %r8
    cmpq %r9, %r8
    jle .Lblock_loop

.Lscalar_start:
    # handle remaining elements (0–3)
.Lscalar_loop:
    cmpq %rcx, %r8
    jge .Ldone
    movq (%rsi,%r8,8), %r10
    addq %r10, %rax
    movq %rax, (%rdx,%r8,8)
    incq %r8
    jmp .Lscalar_loop

.Ldone:
    ret
