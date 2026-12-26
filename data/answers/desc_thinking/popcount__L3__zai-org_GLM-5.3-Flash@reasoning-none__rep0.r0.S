# popcount.S -- AVX2 vectorized 64-bit population count.
#
# void popcount(long n, const unsigned long *a, long *counts)
#   n      -> %rdi
#   a      -> %rsi
#   counts -> %rdx
#
# Counts the set bits of every 64-bit element of `a` into `counts`
# at the same index.

    .text
    .p2align 4
    .globl popcount
    .type   popcount, @function

popcount:
    mov     %rdx, %r11                # %r11 = counts (output pointer)
    mov     %rdi, %rcx                # %rcx = n
    and     $3, %edi                  # %edi = n & 3   (scalar tail length)
    shr     $2, %rcx                  # %rcx = n / 4   (number of full 256-bit blocks)

    # Scalar masks for the tail loop (keeps tail free of 10-byte movabs).
    movabs  $0x5555555555555555, %r8
    movabs  $0x3333333333333333, %r9
    movabs  $0x0f0f0f0f0f0f0f0f, %r10
    movabs  $0x0101010101010101, %rdx

    # Broadcast the masks into vector registers (AVX2).
    vmovq   %r8,  %xmm3
    vmovq   %r9,  %xmm4
    vmovq   %r10, %xmm5
    vpbroadcastq %xmm3, %ymm3         # M1 = 0x5555... per 64-bit lane
    vpbroadcastq %xmm4, %ymm4         # M2 = 0x3333...
    vpbroadcastq %xmm5, %ymm5         # M4 = 0x0f0f...
    vpxor   %ymm6, %ymm6, %ymm6       # zero vector for vpsadbw

    test    %rcx, %rcx
    jz      .Ltail

    .p2align 4
.Lvec_loop:                           # ---- process 4 words at a time ----
    vmovdqu (%rsi), %ymm0              # x = a[i..i+3]
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm3, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0        # x -= (x >> 1) & M1   (2-bit sums)
    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm4, %ymm1, %ymm1
    vpand   %ymm4, %ymm0, %ymm0
    vpaddq  %ymm1, %ymm0, %ymm0        # x = (x & M2) + ((x >> 2) & M2)  (4-bit sums)
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm5, %ymm0, %ymm0        # x = (x + (x >> 4)) & M4  (byte-wise nibble sums, <= 8)
    vpsadbw %ymm6, %ymm0, %ymm0        # sum the 8 bytes of each 64-bit lane
                                       # -> exact popcount (0..64), upper lane bits zero
    vmovdqu %ymm0, (%r11)
    add     $32, %rsi
    add     $32, %r11
    dec     %rcx
    jne     .Lvec_loop

.Ltail:                               # ---- scalar SWAR for the last n & 3 words ----
    test    %edi, %edi
    jz      .Ldone
.Ltail_loop:
    mov     (%rsi), %rax               # x = *a
    mov     %rax, %rcx
    shr     $1, %rcx
    and     %r8, %rcx
    sub     %rcx, %rax                 # x -= (x >> 1) & M1
    mov     %rax, %rcx
    shr     $2, %rcx
    and     %r9, %rcx
    and     %r9, %rax
    add     %rcx, %rax                 # x = (x & M2) + ((x >> 2) & M2)
    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax
    and     %r10, %rax                 # nibble sums, each byte <= 8
    imul    %rdx, %rax                 # byte 7 of product = byte-sum of x
    shr     $56, %rax                  # = popcount(0..64)
    mov     %rax, (%r11)
    add     $8, %rsi
    add     $8, %r11
    dec     %edi
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
