.globl scal
scal:
    // rdi = n, xmm0 = a, rsi = x
    // Broadcast a into ymm1 for vector multiplication
    vbroadcastsd %xmm0, %ymm1

    // Compute q = n / 4, r = n % 4
    movq %rdi, %rcx
    shrq $2, %rcx          // q = n >> 2
    andq $3, %rdi          // r = n & 3

    // Main vector loop processing 4 doubles per iteration
    test %rcx, %rcx
    jz 1f                  // if q == 0, skip to tail

0:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rsi
    decq %rcx
    jnz 0b

1:
    // Tail loop for remaining 0-3 elements
    test %rdi, %rdi
    jz 3f
    movq %rdi, %rcx        // use rcx as tail counter

2:
    vmovsd (%rsi), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi)
    addq $8, %rsi
    decq %rcx
    jnz 2b

3:
    vzeroupper             // clear upper YMM state before returning
    ret
