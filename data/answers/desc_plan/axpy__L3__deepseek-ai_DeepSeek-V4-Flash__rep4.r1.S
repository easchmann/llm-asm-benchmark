.globl axpy
axpy:
    # Arguments:
    #   rdi = n
    #   xmm0 = a
    #   rsi = x
    #   rdx = y

    # Save original n for later tail computation
    mov %rdi, %r8

    # Broadcast 'a' to all 4 lanes of ymm0 for vector operations
    # (only the low 64 bits of xmm0 initially contain 'a')
    vbroadcastsd %xmm0, %ymm0

    # Compute n_vec = n / 4
    mov %rdi, %rcx
    shrq $2, %rcx

    # Test if we have at least 4 elements
    test %rcx, %rcx
    jz .tail_loop_setup

    # Vector loop: process 4 elements at a time
.Lvector_loop:
    vmovupd (%rsi), %ymm1       # Load 4 doubles from x
    vmovupd (%rdx), %ymm2       # Load 4 doubles from y
    vmulpd %ymm0, %ymm1, %ymm1  # ymm1 = a * x   (a in all lanes)
    vaddpd %ymm2, %ymm1, %ymm1  # ymm1 = y + a*x
    vmovupd %ymm1, (%rdx)       # Store result back to y
    addq $32, %rsi              # Advance x pointer by 4 doubles
    addq $32, %rdx              # Advance y pointer by 4 doubles
    dec %rcx
    jnz .Lvector_loop

.tail_loop_setup:
    # Compute rem = n % 4
    mov %r8, %rax
    andq $3, %rax
    test %rax, %rax
    jz .done                    # If no remainder, we're done

    # Tail loop: process remaining elements one at a time
    mov %rax, %rcx
.Ltail_loop:
    movsd (%rsi), %xmm1         # Load double from x
    movsd (%rdx), %xmm2         # Load double from y
    mulsd %xmm0, %xmm1          # xmm1 = a * x  (low 64 bits of xmm0 still hold a)
    addsd %xmm2, %xmm1          # xmm1 = y + a*x
    movsd %xmm1, (%rdx)         # Store result back to y
    addq $8, %rsi
    addq $8, %rdx
    dec %rcx
    jnz .Ltail_loop

.done:
    ret
