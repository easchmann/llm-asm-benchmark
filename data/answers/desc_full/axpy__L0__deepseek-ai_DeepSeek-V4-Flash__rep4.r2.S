.globl axpy
.text

axpy:
    # System V calling convention:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (const double*)
    #   rdx = y (double*)
    
    # Check for small n - process scalar for n < 4
    cmp $4, %rdi
    jl .Lsmall

    # Process 4 elements at a time using AVX
    mov %rdi, %r8           # Save original n
    mov %rdi, %rax          # Save n for later use
    shr $2, %rdi            # n/4 = number of 4-element blocks
    mov $0, %rcx            # loop counter (in elements)

    # Broadcast 'a' to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

.Lloop4:
    # Load 4 doubles from x and y
    vmovupd (%rsi,%rcx,8), %ymm1    # x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2    # y[i..i+3]

    # Compute: y = a*x + y
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1

    # Store result
    vmovupd %ymm1, (%rdx,%rcx,8)

    # Advance
    add $4, %rcx
    dec %rdi
    jnz .Lloop4

    # Handle remainder
    mov %rax, %rdi
    and $3, %rdi            # n % 4 for remainder
    test %rdi, %rdi
    jz .Ldone

    # Process remaining elements starting at index %rcx
    # rsi and rdx already point to the start, so use %rcx as base offset
    shl $3, %rcx            # Convert element index to byte offset
    xor %rax, %rax          # loop counter for remainder

.Lsmall_loop:
    test %rdi, %rdi
    jz .Ldone
    movsd (%rsi,%rcx), %xmm1       # load x[i + remainder_index] (byte offset in rcx)
    mulsd %xmm0, %xmm1              # a * x[i]
    addsd (%rdx,%rcx), %xmm1        # + y[i]
    movsd %xmm1, (%rdx,%rcx)        # store y[i]
    add $8, %rcx                    # advance byte offset
    dec %rdi
    jmp .Lsmall_loop

.Lsmall:
    # Handle 1-3 elements
    xor %rax, %rax          # loop counter = 0
.Lsmall_loop2:
    test %rdi, %rdi
    jz .Ldone
    movsd (%rsi,%rax,8), %xmm1      # load x[i]
    mulsd %xmm0, %xmm1              # a * x[i]
    addsd (%rdx,%rax,8), %xmm1      # + y[i]
    movsd %xmm1, (%rdx,%rax,8)      # store y[i]
    inc %rax
    dec %rdi
    jmp .Lsmall_loop2

.Ldone:
    vzeroupper                      # clear upper AVX state
    ret
