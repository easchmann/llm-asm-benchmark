    .text
    .globl trmv
    .type trmv, @function

trmv:
    # void trmv(long n, const double *L, const double *x, double *y)
    # %rdi = n, %rsi = L, %rdx = x, %rcx = y

    mov     %rdi, %r8          # n
    mov     %rsi, %r9          # L base
    mov     %rdx, %r10         # x base
    mov     %rcx, %r11         # y base

    xor     %rax, %rax         # i = 0
.outer:
    # row pointer = L + i * n * 8
    mov     %rax, %rdx
    imul    %r8, %rdx
    shl     $3, %rdx
    lea     (%r9, %rdx), %rsi

    # count = i + 1
    mov     %rax, %rcx
    inc     %rcx

    # current x position
    mov     %r10, %rdi

    # Initialize single 256-bit accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Number of full 4-element iterations
    mov     %rcx, %rdx
    shr     $2, %rdx

    # Main loop: process 4 doubles at a time
.inner_main:
    vmovupd (%rsi), %ymm1
    vmulpd  (%rdi), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $32, %rsi
    add     $32, %rdi

    dec     %rdx
    jne     .inner_main

    # Epilogue: handle remaining 0-3 elements
    mov     %rcx, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .inner_done

.inner_epi:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    add     $8, %rsi
    add     $8, %rdi
    dec     %rdx
    jne     .inner_epi

.inner_done:
    # Horizontal sum of ymm0 (4 lanes -> scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    movhlps  %xmm0, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0

    # Store y[i]
    movsd   %xmm0, (%r11, %rax, 8)

    # Next row
    inc     %rax
    cmp     %r8, %rax
    jb      .outer

    vzeroupper
    ret

    .size trmv, .-trmv
