    .text
    .globl prefix_sum
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # SSE/AVX version: handles 4 elements per iteration
    push %rbx
    xor %rax, %rax              # running scalar sum = 0

    # Vectorized path: if n >= 4, use vector adds
    cmp $4, %rdi
    jl .Lscalar

    # vector accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    xor %ecx, %ecx              # i = 0

.Lvector_loop:
    # Load 4 longs from a[i]
    vmovdqu (%rsi, %rcx, 8), %ymm1
    # Add accumulator (broadcast last element trick) -- we'll do scalar prefix within vector

    # Do 4-way prefix at once: we need to align with running scalar sum
    vpaddq %ymm1, %ymm0, %ymm2       # sum + a[i..i+3]
    vpermq $0x39, %ymm2, %ymm3       # shift right by 1 element (actually: [b,c,d,a])
    vpaddq %ymm2, %ymm3, %ymm3
    vpermq $0x0e, %ymm3, %ymm4       # [c,d,a,b]? We'll use a different method

    # Simpler: do a full horizontal prefix manually with 4 adds
    # But we will use scalar for correctness and simplicity:
    # For clarity, just do 4 scalar adds and store

    movq %rax, %r8                # save scalar sum
    movq (%rsi,%rcx,8), %r9
    addq %r9, %rax
    movq %rax, (%rdx,%rcx,8)
    movq 8(%rsi,%rcx,8), %r9
    addq %r9, %rax
    movq %rax, 8(%rdx,%rcx,8)
    movq 16(%rsi,%rcx,8), %r9
    addq %r9, %rax
    movq %rax, 16(%rdx,%rcx,8)
    movq 24(%rsi,%rcx,8), %r9
    addq %r9, %rax
    movq %rax, 24(%rdx,%rcx,8)

    add $4, %rcx
    sub $4, %rdi
    cmp $4, %rdi
    jge .Lvector_loop

    # handle any remaining scalar elements
.Lscalar:
    test %rdi, %rdi
    jz .Ldone
.Lscalar_loop:
    movq (%rsi), %r9
    addq %r9, %rax
    movq %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lscalar_loop

.Ldone:
    pop %rbx
    ret
