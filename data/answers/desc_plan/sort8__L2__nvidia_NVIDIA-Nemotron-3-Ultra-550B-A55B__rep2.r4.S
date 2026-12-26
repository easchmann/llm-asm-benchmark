/*
 * sort8 - Sort each block of 8 int64 elements in-place using AVX2
 * System V AMD64 ABI: rdi = n (multiple of 8), rsi = a (array of long)
 */
.text
.globl sort8
.type   sort8, @function
.align  32

/* Sort 4 int64 in a YMM register: compare-swap pairs (0,1) and (2,3) */
.macro SORT4_PAIR reg
    vpermq   $0x4E, \reg, %ymm2           # swap lanes 0<->1, 2<->3 within 128-bit lanes
    vpcmpgtq %ymm2, \reg, %ymm3           # mask = reg > swapped
    vblendvpd %ymm3, \reg, %ymm2, %ymm4   # min = mask ? swapped : reg
    vblendvpd %ymm3, %ymm2, \reg, %ymm5   # max = mask ? reg : swapped
    vblendpd  $0xAA, %ymm4, %ymm5, \reg   # interleave: [min01, max01, min23, max23]
.endm

/* Sort 4 int64 in a YMM register: compare-swap cross lanes (0,2) and (1,3) */
.macro SORT4_CROSS reg
    vperm2i128 $0x01, \reg, \reg, %ymm2   # swap 128-bit halves: [2,3,0,1]
    vpcmpgtq   %ymm2, \reg, %ymm3
    vblendvpd  %ymm3, \reg, %ymm2, %ymm4  # min = mask ? swapped : reg
    vblendvpd  %ymm3, %ymm2, \reg, %ymm5  # max = mask ? reg : swapped
    vperm2i128 $0x30, %ymm4, %ymm5, \reg  # combine: low from min, high from max
.endm

/* Sort 4 int64 in a YMM register: compare-swap middle lanes (1,2) */
.macro SORT4_MIDDLE reg
    vperm2i128 $0x01, \reg, \reg, %ymm2   # swap halves: [2,3,0,1]
    vpermq     $0x44, %ymm2, %ymm2        # align lane2 to lane1: [3,2,1,0]
    vpcmpgtq   %ymm2, \reg, %ymm3         # mask = reg > aligned
    vblendvpd  %ymm3, \reg, %ymm2, %ymm4  # min = mask ? aligned : reg
    vblendvpd  %ymm3, %ymm2, \reg, %ymm5  # max = mask ? reg : aligned
    vblendpd   $0x0C, %ymm4, %ymm5, \reg  # blend: lanes 0,1 from min; 2,3 from max
.endm

/* Lane-wise compare-swap between two YMM registers: reg1 gets min, reg2 gets max */
.macro CMP_SWAP_REGS reg1 reg2
    vpcmpgtq %reg2, %reg1, %ymm2          # mask = reg1 > reg2
    vblendvpd %ymm2, %reg1, %reg2, %ymm3  # min = mask ? reg2 : reg1
    vblendvpd %ymm2, %reg2, %reg1, %reg2  # max = mask ? reg1 : reg2
    vmovdqa  %ymm3, %reg1                 # reg1 = min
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

    /* Sort each half (4 elements) ascending using 5-comparator network */
    SORT4_PAIR   %ymm0
    SORT4_CROSS  %ymm0
    SORT4_MIDDLE %ymm0

    SORT4_PAIR   %ymm1
    SORT4_CROSS  %ymm1
    SORT4_MIDDLE %ymm1

    /* Reverse ymm1 to descending for bitonic merge: [b3,b2,b1,b0] */
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm1   # swap halves
    vpermq     $0x4E, %ymm1, %ymm1          # swap pairs within halves

    /* Bitonic merge: distance 4 (cross-register lane-wise) */
    CMP_SWAP_REGS %ymm0, %ymm1

    /* Distance 2: within each register cross-lane (0,2) and (1,3) */
    SORT4_CROSS %ymm0
    SORT4_CROSS %ymm1

    /* Distance 1: within each register pairwise (0,1) and (2,3) */
    SORT4_PAIR  %ymm0
    SORT4_PAIR  %ymm1

    /* Store sorted block: ymm0 = smallest 4, ymm1 = largest 4 (both ascending) */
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
