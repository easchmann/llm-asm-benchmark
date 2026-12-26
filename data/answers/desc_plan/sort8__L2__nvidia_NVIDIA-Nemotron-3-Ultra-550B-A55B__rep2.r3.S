/*
 * sort8 - Sort each block of 8 int64 elements in-place using AVX2
 * System V AMD64 ABI: rdi = n (multiple of 8), rsi = a (array of long)
 */
.text
.globl sort8
.type   sort8, @function
.align  32

/* Macro to sort 4 int64 elements in a YMM register (lanes 0-3) ascending */
/* Uses ymm2, ymm3, ymm4, ymm5 as temporaries */
.macro SORT4 reg
    /* Stage 1: compare-swap (0,1) and (2,3) */
    vpermq   $0x4E, \reg, %ymm2           # swap lanes 0<->1, 2<->3
    vpcmpgtq %ymm2, \reg, %ymm3           # mask = reg > swapped
    vblendvpd %ymm3, \reg, %ymm2, %ymm4   # min = mask ? swapped : reg
    vblendvpd %ymm3, %ymm2, \reg, %ymm5   # max = mask ? reg : swapped
    vblendpd  $0xAA, %ymm4, %ymm5, \reg   # interleave: [min01, max01, min23, max23]

    /* Stage 2: compare-swap (0,2) and (1,3) - cross 128-bit lanes */
    vperm2i128 $0x01, \reg, \reg, %ymm2   # swap 128-bit halves
    vpcmpgtq   %ymm2, \reg, %ymm3
    vblendvpd  %ymm3, \reg, %ymm2, %ymm4  # min = mask ? swapped : reg
    vblendvpd  %ymm3, %ymm2, \reg, %ymm5  # max = mask ? reg : swapped
    vperm2i128 $0x30, %ymm4, %ymm5, \reg  # combine: low from min, high from max

    /* Stage 3: compare-swap (1,2) - cross 128-bit boundary */
    vperm2i128 $0x01, \reg, \reg, %ymm2   # swap halves
    vpermq     $0x44, %ymm2, %ymm2        # align lane1 and lane2
    vpcmpgtq   %ymm2, \reg, %ymm3
    vblendvpd  %ymm3, \reg, %ymm2, %ymm4  # min = mask ? ymm2 : reg
    vblendvpd  %ymm3, %ymm2, \reg, %ymm5  # max = mask ? reg : ymm2
    vblendpd   $0x02, %ymm4, \reg, \reg   # lane1 = min
    vblendpd   $0x04, %ymm5, \reg, \reg   # lane2 = max
.endm

sort8:
    /* rcx = n / 8 */
    mov     %rdi, %rcx
    shr     $3, %rcx                # rcx = number of blocks
    test    %rcx, %rcx
    jz      .Ldone

    /* Main loop: process one 64-byte block per iteration */
.Lblock_loop:
    /* Load 8 elements (64 bytes) into ymm0 (first 4) and ymm1 (last 4) */
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    /* Sort each half (4 elements) ascending */
    SORT4 %ymm0
    SORT4 %ymm1

    /* Reverse ymm1 to make it descending (for bitonic merge) */
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm1   # swap halves: [6,7,4,5]
    vpermq     $0x4E, %ymm1, %ymm1          # swap pairs: [7,6,5,4]

    /* Bitonic merge step 1: compare-swap corresponding lanes (distance 4) */
    vpcmpgtq   %ymm1, %ymm0, %ymm2          # mask = ymm0 > ymm1
    vblendvpd  %ymm2, %ymm0, %ymm1, %ymm3   # min = mask ? ymm1 : ymm0
    vblendvpd  %ymm2, %ymm1, %ymm0, %ymm1   # max = mask ? ymm0 : ymm1
    vmovdqa    %ymm3, %ymm0                 # ymm0 = min (smaller 4)

    /* Now ymm0 and ymm1 are bitonic sequences of 4. Sort each ascending. */
    SORT4 %ymm0
    SORT4 %ymm1

    /* Store sorted block */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    /* Next block */
    add     $64, %rsi
    dec     %rcx
    jnz     .Lblock_loop

.Ldone:
    vzeroupper
    ret

.size sort8, .-sort8
