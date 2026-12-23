    .text
    .globl scal
    .type scal, @function
    .code64

scal:
    # rdi = n, rsi = x, xmm0 = a

    # Broadcast a to all 4 lanes of a YMM register
    vmovddup  ymm1, xmm0

    # Set up main loop counter: number of 4-double chunks
    mov       rax, rdi
    shr       rax, 2

.Lmain:
    vmulpd    ymm2, ymm1, (rsi)
    vmovupd   (rsi), ymm2
    add       rsi, 32
    dec       rax
    jnz       .Lmain

    # Handle remainder (0 to 3 elements)
    mov       rax, rdi
    and       rax, 3

.Lrem:
    vmulsd    xmm2, xmm0, (rsi)
    vmovsd    (rsi), xmm2
    add       rsi, 8
    dec       rax
    jnz       .Lrem

    vzeroupper
    ret

    .size scal, .-scal
