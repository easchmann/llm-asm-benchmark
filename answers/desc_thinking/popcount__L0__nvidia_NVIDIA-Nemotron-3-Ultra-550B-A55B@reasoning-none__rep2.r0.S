    .text
    .globl popcount
    .type popcount, @function
popcount:
    # Arguments:
    #   rdi = n (long)
    #   rsi = a (const unsigned long *)
    #   rdx = counts (long *)
    #
    # Registers used:
    #   rdi, rsi, rdx: arguments (clobbered)
    #   rcx: loop index / counter
    #   rax: current value v, popcnt result
    #   r8:  copy of n for vector loop limit
    #   r9:  vector loop count (n/4)
    #   ymm0-ymm5: vector temporaries
    #
    # AVX2 256-bit processes 4 x 64-bit elements per iteration.
    # Scalar fallback uses hardware POPCNT (SSE4.2, baseline for x86-64).

    testq   %rdi, %rdi
    jle     .Ldone                # n <= 0 (should not happen per spec, but safe)

    movq    %rdi, %r8             # r8 = n
    shrq    $2, %rdi              # rdi = n / 4
    testq   %rdi, %rdi
    je      .Lscalar              # n < 4, skip vector loop

    vzeroupper                    # avoid AVX/SSE transition penalty

.Lvec_loop:
    # Load 4 x 64-bit values from a
    vmovdqu (%rsi), %ymm0
    addq    $32, %rsi

    # ---- 8-bit population count (VPLOOKUP / PSHUFB method) ----
    # ymm0 = 32 bytes = 4 x uint64
    vmovdqa %ymm0, %ymm1          # keep copy for high nibbles

    # Low nibbles
    vandps  .Lmask_low(%rip), %ymm0, %ymm0
    vpshufb .Lnibble_lut(%rip), %ymm0, %ymm0

    # High nibbles
    vpsrlq  $4, %ymm1, %ymm1
    vandps  .Lmask_low(%rip), %ymm1, %ymm1
    vpshufb .Lnibble_lut(%rip), %ymm1, %ymm1

    # Sum low + high = popcount per byte
    vpaddb  %ymm1, %ymm0, %ymm0

    # ---- Horizontal reduction: byte -> qword ----
    # 1) byte -> word (popcnt per 16-bit)
    vpaddq  .Lzero(%rip), %ymm0, %ymm1   # zero-extend bytes to words via maddubs? Simpler: use psadbw trick
    # Actually use PSADBW against zero: sums bytes into 64-bit chunks (two per 128-bit lane)
    vpxor   %ymm1, %ymm1, %ymm1          # zero
    vpsadbw %ymm1, %ymm0, %ymm0          # ymm0 now has 4 x 64-bit popcounts (two per lane)
    # vpsadbw produces two 64-bit sums per 128-bit lane: [sum0, sum1, sum2, sum3]
    # But we have 4 qwords total, each 64-bit popcount is in the low 64 bits of each 128-bit lane? Wait.
    # vpsadbw on 256-bit: treats as two 128-bit lanes. Each lane: sums 8 bytes -> 64-bit, next 8 bytes -> 64-bit.
    # So result: [sum_bytes0-7, sum_bytes8-15, sum_bytes16-23, sum_bytes24-31].
    # Our 4 uint64 are bytes 0-7, 8-15, 16-23, 24-31. Perfect! Each 64-bit sum is the popcount of one uint64.
    # No further shuffling needed.

    # Store 4 x 64-bit counts
    vmovdqu %ymm0, (%rdx)
    addq    $32, %rdx

    decq    %rdi
    jne     .Lvec_loop

.Lscalar:
    # Remainder: n % 4 elements
    movq    %r8, %rcx
    andq    $3, %rcx
    jz      .Ldone

.Lscalar_loop:
    movq    (%rsi), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 32
.Lmask_low:
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f

.Lnibble_lut:
    # popcount of 0..15
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.Lzero:
    .quad 0, 0, 0, 0

    .size popcount, .-popcount
