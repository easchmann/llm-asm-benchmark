.section .text
.globl scal
.type scal, @function
scal:
    # Arguments per System V AMD64 ABI:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (double *)

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # If n < 4, skip vector loop
    cmp $3, %rdi
    jbe .L_scalar_loop

    # Vector loop: process 4 doubles per iteration (256-bit / 32 bytes)
    mov %rdi, %rcx
    shr $2, %rcx              # RCX = n / 4

.L_vector_loop:
    vmovupd (%rsi), %ymm1     # Load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1 # Multiply by broadcasted 'a'
    vmovupd %ymm1, (%rsi)     # Store 4 doubles (unaligned)
    add $32, %rsi             # Advance pointer by 4 * 8 bytes
    dec %rcx
    jnz .L_vector_loop

    # Handle remainder (n % 4)
    and $3, %rdi              # RDI = n % 4
    jz .L_done

.L_scalar_loop:
    # Process remaining 1, 2, or 3 elements using scalar SSE2
    mov %rdi, %rcx            # RCX = remainder count

.L_scalar_element:
    vmovsd (%rsi), %xmm1      # Load one double
    vmulsd %xmm0, %xmm1, %xmm1 # Multiply by scalar 'a' (in XMM0)
    vmovsd %xmm1, (%rsi)      # Store one double
    add $8, %rsi              # Advance pointer by 8 bytes
    dec %rcx
    jnz .L_scalar_element

.L_done:
    vzeroupper                # Clear upper YMM state for ABI compliance
    ret

.size scal, .-scal
