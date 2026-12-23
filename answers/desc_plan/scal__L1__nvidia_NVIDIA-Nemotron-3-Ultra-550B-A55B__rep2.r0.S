.section .text
.globl scal
.type scal, @function
scal:
    # RDI = n, RSI = x, XMM0 = a
    # Compute vector iteration count (n / 4) in RCX
    mov     %rdi, %rcx            # copy n
    shr     $2, %rcx              # rcx = n >> 2

    # Compute remainder (n % 4) in RDI
    and     $3, %rdi              # rdi = n & 3

    # Broadcast scalar a to all four lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: process 4 doubles (32 bytes) per iteration
    test    %rcx, %rcx
    jz      .Lremainder
.Lvector_loop:
    vmovupd (%rsi), %ymm1         # load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = ymm1 * ymm0 (broadcasted a)
    vmovupd %ymm1, (%rsi)         # store 4 doubles (unaligned)
    add     $32, %rsi             # advance pointer by 32 bytes
    dec     %rcx
    jnz     .Lvector_loop

    # Remainder loop: process 1 double (8 bytes) per iteration
.Lremainder:
    test    %rdi, %rdi
    jz      .Ldone
.Lscalar_loop:
    movsd   (%rsi), %xmm1         # load one double
    mulsd   %xmm0, %xmm1          # xmm1 = xmm1 * xmm0 (scalar a)
    movsd   %xmm1, (%rsi)         # store one double
    add     $8, %rsi              # advance pointer by 8 bytes
    dec     %rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                    # clear upper YMM state for SSE compatibility
    ret
.size scal, .-scal
