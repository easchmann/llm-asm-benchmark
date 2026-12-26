.globl scal
.type scal, @function
.align 16
scal:
    # System V AMD64 calling convention:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (double*)
    #
    # Multiply each element of x by a, in place.

    vbroadcastsd %xmm0, %ymm0        # Broadcast scalar a to all 4 lanes of YMM0

    mov %rdi, %rax                   # rax = n
    shr $2, %rax                     # rax = n / 4 (number of 256-bit iterations)
    and $3, %rdi                     # rdi = n % 4 (remainder count)

    test %rax, %rax
    jz 1f                            # Jump to remainder handling if no full vectors

    .p2align 4
0:  vmovupd (%rsi), %ymm1            # Load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1       # Multiply by a
    vmovupd %ymm1, (%rsi)            # Store back
    add $32, %rsi                    # Advance pointer by 4*8 = 32 bytes
    dec %rax
    jnz 0b

1:  test %rdi, %rdi                  # Check remainder count
    jz 2f                            # If zero, done

    # Process 1-3 remaining elements with scalar instructions
    .p2align 4
3:  vmovsd (%rsi), %xmm1             # Load one double
    vmulsd %xmm0, %xmm1, %xmm1       # Multiply by a (low lane of xmm0 = a)
    vmovsd %xmm1, (%rsi)             # Store back
    add $8, %rsi
    dec %rdi
    jnz 3b

2:  vzeroupper                       # Clear upper halves of YMM registers for SSE compatibility
    ret
.size scal, .-scal
