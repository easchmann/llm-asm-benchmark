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

    # Initialize 4-wide accumulators
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    # Number of full 4-element iterations
    mov     %rcx, %rdx
    shr     $2, %rdx

    # Main loop: process 4 doubles at a time
.inner_main:
    vmovapd (%rsi), %ymm4
    vmulpd  (%rdi), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovapd 8(%rsi), %ymm5
    vmulpd  8(%rdi), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovapd 16(%rsi), %ymm6
    vmulpd  16(%rdi), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovapd 24(%rsi), %ymm7
    vmulpd  24(%rdi), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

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
    vmovapd (%rsi), %ymm4
    vmulpd  (%rdi), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    add     $8, %rsi
    add     $8, %rdi
    dec     %rdx
    jne     .inner_epi

.inner_done:
    # Horizontal sum of 4 accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    # ymm0 = [a, b, c, d]; compute a+b+c+d
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    # xmm0 = [a+c, b+d]
    movhlps  %xmm0, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0
    # xmm0[0] = a+b+c+d

    # Store y[i]
    movsd   %xmm0, (%r11, %rax, 8)

    # Next row
    inc     %rax
    cmp     %r8, %rax
    jb      .outer

    vzeroupper
    ret

    .size trmv, .-trmv
