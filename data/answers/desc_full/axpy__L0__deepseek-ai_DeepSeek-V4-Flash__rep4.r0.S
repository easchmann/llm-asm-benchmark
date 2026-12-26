.globl axpy
.text

axpy:
    # System V calling convention:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (const double*)
    #   rdx = y (double*)
    #
    # We need to preserve: rbx, rbp, r12-r15
    # (but we'll only use rdi, rsi, rdx, and vector registers)

    # Check for small n - process scalar for n < 4
    cmp $4, %rdi
    jl .Lsmall

    # Process 4 elements at a time using AVX
    mov %rdi, %rax          # Save n
    shr $2, %rdi            # n/4 = number of 4-element blocks
    mov $0, %rcx            # loop counter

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

    # Restore original n and handle remainder
    mov %rax, %rdi
    and $3, %rdi            # n % 4 for remainder
    shl $2, %rcx            # index offset for remainder (i*4)
    test %rdi, %rdi
    jz .Ldone

    # Process remaining elements
    # Offset rsi and rdx to point at the first remaining element
    add %rcx, %rsi
    add %rcx, %rdx
    jmp .Lsmall

.Lsmall:
    # Handle 1-3 elements (or the remainder)
    # At this point: rdi = remaining count, rsi = x, rdx = y
    xor %rax, %rax          # loop counter = 0
.Lsmall_loop:
    test %rdi, %rdi
    jz .Ldone
    movsd (%rsi,%rax,8), %xmm1      # load x[i]
    mulsd %xmm0, %xmm1              # a * x[i]
    addsd (%rdx,%rax,8), %xmm1      # + y[i]
    movsd %xmm1, (%rdx,%rax,8)      # store y[i]
    inc %rax
    dec %rdi
    jmp .Lsmall_loop

.Ldone:
    vzeroupper                      # clear upper AVX state
    ret
