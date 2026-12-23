.section .text
.globl scal
.type scal, @function
scal:
    # void scal(long n, double a, double *x)
    # rdi = n, xmm0 = a, rsi = x

    testq   %rdi, %rdi          # Check if n <= 0
    jle     .Lend               # If n <= 0, return (though spec says n >= 1)

    # Broadcast scalar 'a' (in xmm0) to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Check if we can enter vector loop (n >= 4)
    cmpq    $3, %rdi
    jle     .Lscalar            # If n < 4, jump to scalar cleanup

.Lvector_loop:
    # Load 4 doubles (256 bits) from x
    vmovupd (%rsi), %ymm1
    # Multiply by broadcasted a
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store 4 doubles back to x
    vmovupd %ymm1, (%rsi)

    addq    $32, %rsi           # Advance pointer by 4 * 8 bytes
    subq    $4, %rdi            # Decrement count by 4
    cmpq    $3, %rdi
    jg      .Lvector_loop       # Continue while n >= 4

.Lscalar:
    # Process remaining 0-3 elements using scalar SSE2 instructions
    # xmm0 still holds 'a' in its lower 64 bits
    testq   %rdi, %rdi
    jle     .Lend

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1       # Load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1 # Multiply by a
    vmovsd  %xmm1, (%rsi)       # Store result
    addq    $8, %rsi            # Advance pointer by 8 bytes
    decq    %rdi                # Decrement count
    jne     .Lscalar_loop

.Lend:
    ret

.size scal, .-scal
