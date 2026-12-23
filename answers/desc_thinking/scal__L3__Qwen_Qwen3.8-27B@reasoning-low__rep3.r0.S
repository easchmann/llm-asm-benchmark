    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a

    # Broadcast a to all 4 lanes of a YMM register
    vmovddup  ymm1, xmm0          # ymm1 = [a, a, a, a]

    # Set up main loop counter: number of 4-double chunks
    mov       rax, rdi            # rax = n
    shr       rax, 2              # rax = n / 4

.Lmain:
    vmulpd    ymm2, ymm1, [rsi]  # ymm2 = a * x[0..3] (unaligned load)
    vmovupd   [rsi], ymm2        # store back (unaligned store)
    add       rsi, 32            # advance by 4 doubles
    dec       rax
    jnz       .Lmain

    # Handle remainder (0 to 3 elements)
    mov       rax, rdi            # original n
    and       rax, 3              # rax = n % 4

.Lrem:
    vmulsd    xmm2, xmm0, [rsi]  # scalar multiply
    vmovsd    [rsi], xmm2
    add       rsi, 8
    dec       rax
    jnz       .Lrem

    vzeroupper
    ret

    .size scal, .-scal
