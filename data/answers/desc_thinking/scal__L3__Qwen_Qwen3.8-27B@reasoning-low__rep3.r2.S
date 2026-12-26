    .text
    .globl scal
    .type scal, @function
    .code64

scal:
    # System V calling convention: rdi = n, rsi = x, xmm0 = a

    # Broadcast a (low 64 bits of xmm0) to all 4 lanes of ymm1
    vmovddup  xmm0, ymm1

    # Main loop: process 4 doubles (32 bytes) at a time
    mov       rax, rdi
    shr       rax, $2

.Lmain:
    vmulpd    (rsi), ymm1, ymm2
    vmovupd   ymm2, (rsi)
    add       rsi, $32
    dec       rax
    jnz       .Lmain

    # Handle remainder (0 to 3 elements)
    mov       rax, rdi
    and       rax, $3

.Lrem:
    vmulsd    (rsi), xmm0, xmm2
    vmovsd    xmm2, (rsi)
    add       rsi, $8
    dec       rax
    jnz       .Lrem

    vzeroupper
    ret

    .size scal, .-scal
