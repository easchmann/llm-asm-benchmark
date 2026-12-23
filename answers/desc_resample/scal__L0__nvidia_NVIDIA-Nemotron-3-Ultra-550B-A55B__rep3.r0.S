.section .text
.globl scal
.type scal, @function
scal:
    # void scal(long n, double a, double *x)
    # %rdi = n
    # %xmm0 = a
    # %rsi = x

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Vectorized loop: process 4 doubles (256 bits) per iteration
    movq %rdi, %rcx
    shrq $2, %rcx            # rcx = n / 4
    testq %rcx, %rcx
    jz .Lscalar_cleanup      # Skip vector loop if n < 4

.Lvector_loop:
    vmovupd (%rsi), %ymm1    # Load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1  # Multiply by broadcasted 'a'
    vmovupd %ymm1, (%rsi)    # Store 4 doubles
    addq $32, %rsi           # Advance pointer by 4 * 8 bytes
    decq %rcx
    jnz .Lvector_loop

.Lscalar_cleanup:
    # Remainder loop: process remaining 0-3 elements
    andq $3, %rdi            # rdi = n % 4
    testq %rdi, %rdi
    jz .Lexit

.Lscalar_loop:
    movsd (%rsi), %xmm1      # Load double
    mulsd %xmm0, %xmm1       # Multiply by 'a' (still in xmm0)
    movsd %xmm1, (%rsi)      # Store double
    addq $8, %rsi            # Advance pointer by 8 bytes
    decq %rdi
    jnz .Lscalar_loop

.Lexit:
    vzeroupper               # Clear upper YMM state for SSE compatibility
    ret

.size scal, .-scal
