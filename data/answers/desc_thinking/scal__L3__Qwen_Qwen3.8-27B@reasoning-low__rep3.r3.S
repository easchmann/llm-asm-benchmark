    .text
    .globl scal
    .type scal, @function
    .code64

scal:
    # System V calling convention: rdi = n, rsi = x, xmm0 = a

    # Broadcast a (low 64 bits of xmm0) to all 4 lanes of ymm1
    vbroadcastsd ymm1, xmm0

    # Main loop: process 4 doubles (32 bytes) at a time
    movq    rdi, rax
    shrq    $2, rax

.Lmain:
    vmulpd    ymm1, (rsi), ymm2
    vmovupd   ymm2, (rsi)
    addq      $32, rsi
    decq      rax
    jnz       .Lmain

    # Handle remainder (0 to 3 elements)
    movq    rdi, rax
    andq    $3, rax

.Lrem:
    vmulsd    xmm0, (rsi), xmm2
    vmovsd    xmm2, (rsi)
    addq      $8, rsi
    decq      rax
    jnz       .Lrem

    vzeroupper
    ret

    .size scal, .-scal
