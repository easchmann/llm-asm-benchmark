.text
.globl scal
.type scal, @function
scal:
    # rdi = n (length)
    # rsi = x (pointer to array)
    # xmm0 = a (scalar multiplier)

    # Initialize element index to 0
    xor %rcx, %rcx

    # If n < 4, skip vector loop entirely
    cmp $3, %rdi
    jbe .L_scalar_loop

    # rax = n rounded down to multiple of 4 (end index for vector loop)
    mov %rdi, %rax
    and $-4, %rax

    # Broadcast scalar a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

.L_vector_loop:
    # Load 4 doubles (32 bytes) from x + 8*rcx
    vmovupd (%rsi,%rcx,8), %ymm1
    # Multiply by a
    vmulpd %ymm0, %ymm1, %ymm1
    # Store back to x + 8*rcx
    vmovupd %ymm1, (%rsi,%rcx,8)

    # Advance index by 4
    add $4, %rcx
    # Loop until rcx == rax
    cmp %rax, %rcx
    jne .L_vector_loop

.L_scalar_loop:
    # Handle remaining 0..3 elements (or all elements if n < 4)
    # rcx = current index, rdi = n
    cmp %rdi, %rcx
    jge .L_done

    # Load one double
    vmovsd (%rsi,%rcx,8), %xmm1
    # Multiply low lane by a (in xmm0)
    vmulsd %xmm0, %xmm1, %xmm1
    # Store back
    vmovsd %xmm1, (%rsi,%rcx,8)

    inc %rcx
    jmp .L_scalar_loop

.L_done:
    # Clean up upper YMM state for legacy SSE callers
    vzeroupper
    ret

.size scal, .-scal
