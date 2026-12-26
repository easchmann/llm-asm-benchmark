# void popcount(long n, const unsigned long *a, long *counts)
#
# counts[i] = popcount(a[i])  (number of set bits in the 64-bit element a[i])
#
# System V AMD64: n -> RDI, a -> RSI, counts -> RDX
# Uses AVX2 for groups of 4 elements, plain scalar SWAR for the tail.

    .text
    .globl popcount
    .type popcount, @function
popcount:
    # ---- Vector constants (broadcast into YMM4..YMM7) ----
    movabs $0x5555555555555555, %rax
    vmovq  %rax, %xmm4
    vpbroadcastq %xmm4, %ymm4            # mask 0101.... used for step 1/2
    movabs $0x3333333333333333, %rax
    vmovq  %rax, %xmm5
    vpbroadcastq %xmm5, %ymm5            # mask 0011.... used for step 2
    movabs $0x0f0f0f0f0f0f0f0f, %rax
    vmovq  %rax, %xmm6
    vpbroadcastq %xmm6, %ymm6            # mask 00001111.... step 3
    movabs $0x00000000000000ff, %r11
    vmovq  %r11, %xmm7
    vpbroadcastq %xmm7, %ymm7            # final low-byte mask

    # ---- Scalar constants for the tail loop ----
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0f0f0f0f0f0f0f0f, %r10
    # r11 already holds 0x00000000000000ff (final mask)

    # ---- Main AVX2 loop: process floor(n/4) groups of 4 elements ----
    mov    %rdi, %rcx
    shr    $2, %rcx                      # number of 4-element groups
    jz     .Ltail
.Lmain_loop:
    vmovdqu (%rsi), %ymm0                # 4 x 64-bit elements

    # x = x - ((x >> 1) & 0x5555...)
    vpsrlq $1, %ymm0, %ymm1
    vpand  %ymm4, %ymm1, %ymm1
    vpsubq %ymm1, %ymm0, %ymm0

    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    vpsrlq $2, %ymm0, %ymm1
    vpand  %ymm5, %ymm1, %ymm1
    vpand  %ymm5, %ymm0, %ymm0
    vpaddq %ymm1, %ymm0, %ymm0

    # x = (x + (x >> 4)) & 0x0f0f...
    vpsrlq $4, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpand  %ymm6, %ymm0, %ymm0           # each byte now holds a count <= 8

    # Horizontal fold inside each 64-bit lane:
    # every per-byte sum stays <= 16/32/64 (< 256), so no carry can
    # leak between byte slots within the lane and the plain adds are exact.
    vpsrlq $8,  %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpsrlq $16, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpsrlq $32, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0

    vpand  %ymm7, %ymm0, %ymm0           # keep the low byte (0..64) only
    vmovdqu %ymm0, (%rdx)

    add    $32, %rsi
    add    $32, %rdx
    dec    %rcx
    jnz    .Lmain_loop

    # ---- Scalar tail: handle n mod 4 elements ----
.Ltail:
    and    $3, %edi                      # remaining count (0..3), destroys n
    jz     .Ldone
.Ltail_loop:
    mov    (%rsi), %rax                  # x

    # x = x - ((x >> 1) & 0x5555...)
    mov    %rax, %rcx
    shr    $1, %rcx
    and    %r8, %rcx
    sub    %rcx, %rax

    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    mov    %rax, %rcx
    shr    $2, %rcx
    and    %r9, %rcx
    and    %r9, %rax
    add    %rcx, %rax

    # x = (x + (x >> 4)) & 0x0f0f...
    mov    %rax, %rcx
    shr    $4, %rcx
    add    %rcx, %rax
    and    %r10, %rax                    # each byte holds a count <= 8

    # x = x + (x >> 8) + (x >> 16) + (x >> 32)
    # (per-byte sums never reach 256, so no inter-byte carries occur)
    mov    %rax, %rcx
    shr    $8, %rcx
    add    %rcx, %rax
    mov    %rax, %rcx
    shr    $16, %rcx
    add    %rcx, %rax
    mov    %rax, %rcx
    shr    $32, %rcx
    add    %rcx, %rax

    and    %r11, %rax                    # isolate the 0..64 result
    mov    %rax, (%rdx)

    add    $8, %rsi
    add    $8, %rdx
    dec    %rdi
    jnz    .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount
