    .globl axpy
    .type axpy, @function

axpy:
    # %rdi = n, %xmm0 = a, %rsi = x, %rdx = y

    # Broadcast scalar a into a YMM register
    vbroadcastsd %xmm0, %ymm1

    # Main loop: process 4 doubles (32 bytes) per iteration
    mov     %rdi, %rcx
    shr     $2, %rcx

1:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rdx), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     1b

    # Tail loop: handle remaining 1-3 elements
    mov     %rdi, %rcx
    and     $3, %rcx

2:
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  (%rdx), %xmm3, %xmm3
    movsd   %xmm3, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     2b

    vzeroupper
    ret
