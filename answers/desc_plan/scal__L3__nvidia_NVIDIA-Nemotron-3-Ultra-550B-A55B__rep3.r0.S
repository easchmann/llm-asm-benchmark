.text
.globl scal
.type scal, @function

scal:
    # RDI = n (number of elements, >= 1)
    # XMM0 = a (scalar multiplier)
    # RSI = x (pointer to array)

    # Compute vector loop count (n / 4) and remainder (n % 4)
    movq    %rdi, %rcx        # copy n to RCX
    shrq    $2, %rcx          # RCX = n / 4 (vector iterations)
    andq    $3, %rdi          # RDI = n % 4 (remainder)
    movq    %rdi, %rdx        # RDX = remainder counter

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: process 4 doubles (32 bytes) per iteration
    testq   %rcx, %rcx
    jz      .Lremainder

.Lvec:
    vmovupd (%rsi), %ymm1     # load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1  # multiply by broadcasted 'a'
    vmovupd %ymm1, (%rsi)     # store back 4 doubles
    addq    $32, %rsi         # advance pointer by 32 bytes
    decq    %rcx
    jnz     .Lvec

    # Transition from AVX to SSE to avoid penalty
    vzeroupper

# Remainder loop: process 1 double (8 bytes) per iteration
.Lremainder:
    testq   %rdx, %rdx
    jz      .Ldone

.Lrem:
    movsd   (%rsi), %xmm1     # load one double
    mulsd   %xmm0, %xmm1      # multiply by scalar 'a' (in XMM0)
    movsd   %xmm1, (%rsi)     # store back
    addq    $8, %rsi          # advance pointer by 8 bytes
    decq    %rdx
    jnz     .Lrem

.Ldone:
    ret

.size scal, .-scal
