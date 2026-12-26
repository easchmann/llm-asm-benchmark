.section .text
.globl scal
.type scal, @function
.p2align 4
scal:
    # System V AMD64 ABI arguments:
    #   RDI = n (long)
    #   RSI = x (double *)
    #   XMM0 = a (double)

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop counter: n / 4
    movq %rdi, %rcx
    shrq $2, %rcx
    testq %rcx, %rcx
    jz 1f                     # Skip vector loop if n < 4

vec_loop:
    vmovupd (%rsi), %ymm1     # Load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1 # Multiply by broadcasted 'a'
    vmovupd %ymm1, (%rsi)     # Store 4 doubles
    addq $32, %rsi            # Advance pointer by 4 * 8 bytes
    decq %rcx
    jnz vec_loop

1:  # Scalar tail loop for remainder (n % 4) elements
    movq %rdi, %rdx
    andq $3, %rdx             # rdx = n % 4
    testq %rdx, %rdx
    jz done

scalar_loop:
    movsd (%rsi), %xmm1       # Load one double
    mulsd %xmm0, %xmm1        # Multiply by scalar 'a' (still in xmm0)
    movsd %xmm1, (%rsi)       # Store result
    addq $8, %rsi             # Advance pointer by 8 bytes
    decq %rdx
    jnz scalar_loop

done:
    vzeroupper                # Avoid AVX-SSE transition penalty
    ret
.size scal, .-scal
