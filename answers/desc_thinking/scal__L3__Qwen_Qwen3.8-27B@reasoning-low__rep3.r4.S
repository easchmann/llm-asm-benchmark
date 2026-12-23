    .text
    .globl scal
    .type scal, @function
    .code64

scal:
    # System V calling convention: rdi = n, rsi = x, xmm0 = a

    # Broadcast a (low 64 bits of xmm0) to all 4 lanes of ymm1
    vmovddup  ymm1, xmm0

    # Main loop: process 4 doubles (32 bytes) at a time
    mov     rax, rdi
    shr     $2, rax

.Lmain:
    vmulpd    ymm1, ymmword ptr (rsi), ymm2
    vmovupd   ymm2, ymmword ptr (rsi)
    add     $32, rsi
    dec     rax
    jnz     .Lmain

    # Handle remainder (0 to 3 elements)
    mov     rax, rdi
    and     $3, rax

.Lrem:
    vmulsd    xmm0, qword ptr (rsi), xmm2
    vmovsd    xmm2, qword ptr (rsi)
    add     $8, rsi
    dec     rax
    jnz     .Lrem

    vzeroupper
    ret

    .size scal, .-scal
