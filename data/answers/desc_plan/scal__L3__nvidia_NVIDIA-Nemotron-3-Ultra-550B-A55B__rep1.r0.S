.text
.globl scal
.type scal, @function
scal:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (double*)

    # Broadcast scalar 'a' to all lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: process 4 doubles per iteration (AVX2, 256-bit)
    movq %rdi, %rcx          # copy n to RCX
    shrq $2, %rcx            # RCX = n / 4 (vector iteration count)
    testq %rcx, %rcx
    jz .Lremainder           # skip vector loop if n < 4

.Lvector_loop:
    vmovupd (%rsi), %ymm1    # load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1  # multiply by broadcasted 'a'
    vmovupd %ymm1, (%rsi)    # store 4 doubles back
    addq $32, %rsi           # advance pointer by 32 bytes (4 * 8)
    decq %rcx
    jnz .Lvector_loop

    # Remainder loop: process 0-3 remaining elements (scalar SSE2)
.Lremainder:
    andq $3, %rdi            # RDI = n % 4
    testq %rdi, %rdi
    jz .Lend                 # no remainder elements

.Lremainder_loop:
    movsd (%rsi), %xmm1      # load one double
    mulsd %xmm0, %xmm1       # multiply by 'a' (low 64 bits of XMM0)
    movsd %xmm1, (%rsi)      # store back
    addq $8, %rsi            # advance pointer by 8 bytes
    decq %rdi
    jnz .Lremainder_loop

.Lend:
    vzeroupper               # clear upper YMM state to avoid AVX-SSE transition penalty
    ret

.size scal, .-scal
