    .text
    .globl trmv
    .type trmv, @function

trmv:
    # void trmv(long n, const double *L, const double *x, double *y)
    # %rdi = n, %rsi = L, %rdx = x, %rcx = y
    #
    # y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
    #
    # Registers (all caller-saved):
    #   %r8  = n
    #   %r9  = L base
    #   %r10 = x base
    #   %r11 = y base
    #   %rax = i (outer loop index)
    #   %rcx = count (i+1)
    #   %rdx = inner loop counter
    #   %rsi = row pointer (current position in L row)
    #   %rdi = current x position

    mov     %rdi, %r8          # n
    mov     %rsi, %r9          # L base
    mov     %rdx, %r10         # x base
    mov     %rcx, %r11         # y base

    xor     %rax, %rax         # i = 0
.outer:
    # row pointer = L + i * n
    lea     (%r9, %rax, %r8, 8), %rsi

    # count = i + 1
    lea     (%rax, $1), %rcx

    # current x position
    mov     %r10, %rdi

    # Initialize 4-wide accumulators
    xorps   %ymm0, %ymm0
    xorps   %ymm1, %ymm1
    xorps   %ymm2, %ymm2
    xorps   %ymm3, %ymm3

    # Number of full 4-element iterations
    mov     %rcx, %rdx
    shr     %rdx, $2

    # Main loop: process 4 doubles at a time
    .inner_main:
        vmulpd  (%rsi), %ymm4
        vmulpd  (%rdi), %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmulpd  8(%rsi), %ymm5
        vmulpd  8(%rdi), %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1

        vmulpd  16(%rsi), %ymm6
        vmulpd  16(%rdi), %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2

        vmulpd  24(%rsi), %ymm7
        vmulpd  24(%rdi), %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3

        add     $32, %rsi
        add     $32, %rdi

        dec     %rdx
        jne     .inner_main

    # Epilogue: handle remaining 0–3 elements
    mov     %rcx, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .inner_done

    .inner_epi:
        vmulpd  (%rsi), %ymm4
        vmulpd  (%rdi), %ymm4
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
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vaddpd   %xmm1, %xmm0, %xmm0   # xmm0 = [a+c, b+d]
    movhlps  %xmm0, %xmm1          # xmm1 low = b+d
    vaddsd   %xmm1, %xmm0, %xmm0   # xmm0[0] = a+b+c+d

    # Store y[i]
    movsd   %xmm0, (%r11, %rax, 8)

    # Next row
    inc     %rax
    cmp     %r8, %rax
    jb      .outer

    vzeroupper
    ret

    .size trmv, .-trmv
