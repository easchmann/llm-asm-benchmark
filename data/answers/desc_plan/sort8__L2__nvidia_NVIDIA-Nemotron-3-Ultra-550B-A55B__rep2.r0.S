/*
 * sort8 - Sort each block of 8 int64 elements in-place using AVX2
 * System V AMD64 ABI: rdi = n (multiple of 8), rsi = a (array of long)
 */
#include <sys/asm.h>

.text
.globl sort8
.type   sort8, @function
.align  32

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

    /* ============================================================
     * 8-element sorting network (Batcher's odd-even merge, 22 comparators)
     * ymm0 lanes 0-3 hold indices 0-3; ymm1 lanes 0-3 hold indices 4-7
     * ============================================================ */

    /* ---- Stage 1: (0,1)(2,3) in ymm0 ; (4,5)(6,7) in ymm1 ---- */
    vpermq   $0x4E, %ymm0, %ymm2            # swap lanes 0<->1, 2<->3
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm4    # min
    vblendvpd %ymm3, %ymm0, %ymm2, %ymm5    # max
    vblendpd  $0xAA, %ymm5, %ymm4, %ymm0    # [min01, max01, min23, max23]

    vpermq   $0x4E, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
    vblendvpd %ymm3, %ymm1, %ymm2, %ymm5
    vblendpd  $0xAA, %ymm5, %ymm4, %ymm1

    /* ---- Stage 2: (0,2)(1,3) in ymm0 ; (4,6)(5,7) in ymm1 ---- */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2   # swap 128-bit halves
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm4    # min
    vblendvpd %ymm3, %ymm0, %ymm2, %ymm5    # max
    vperm2i128 $0x20, %ymm5, %ymm4, %ymm0   # low from min, high from max

    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
    vblendvpd %ymm3, %ymm1, %ymm2, %ymm5
    vperm2i128 $0x20, %ymm5, %ymm4, %ymm1

    /* ---- Stage 3: (1,2) in ymm0 ; (5,6) in ymm1 (cross 128-bit lanes) ---- */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2
    vpermq     $0xB1, %ymm2, %ymm2           # align lane1=H0, lane2=L1
    vpcmpgtq   %ymm2, %ymm0, %ymm3
    vblendvpd  %ymm3, %ymm2, %ymm0, %ymm4    # min
    vblendvpd  %ymm3, %ymm0, %ymm2, %ymm5    # max
    vblendpd   $0x02, %ymm4, %ymm0, %ymm0    # lane1 = min
    vblendpd   $0x04, %ymm5, %ymm0, %ymm0    # lane2 = max

    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2
    vpermq     $0xB1, %ymm2, %ymm2
    vpcmpgtq   %ymm2, %ymm1, %ymm3
    vblendvpd  %ymm3, %ymm2, %ymm1, %ymm4
    vblendvpd  %ymm3, %ymm1, %ymm2, %ymm5
    vblendpd   $0x02, %ymm4, %ymm1, %ymm1
    vblendpd   $0x04, %ymm5, %ymm1, %ymm1

    /* ---- Stage 4: (0,4)(1,5)(2,6)(3,7) cross registers, same lane ---- */
    vpcmpgtq  %ymm1, %ymm0, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3    # min -> ymm3
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm1    # max -> ymm1
    vmovdqa   %ymm3, %ymm0                  # ymm0 = min

    /* ---- Stage 5: (2,4)(3,5) cross registers, cross 128-bit ---- */
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2   # ymm2 = [6,7,4,5]
    vpcmpgtq   %ymm2, %ymm0, %ymm3
    vblendvpd  %ymm3, %ymm2, %ymm0, %ymm4   # min
    vblendvpd  %ymm3, %ymm0, %ymm2, %ymm5   # max
    vperm2i128 $0x20, %ymm4, %ymm0, %ymm0   # ymm0[2,3] = min(2,4), min(3,5)
    vperm2i128 $0x01, %ymm5, %ymm5, %ymm2   # ymm2 low128 = max(2,4), max(3,5)
    vperm2i128 $0x20, %ymm1, %ymm2, %ymm1   # ymm1[0,1] = max(2,4), max(3,5)

    /* ---- Stage 6: (1,2) ymm0 ; (3,4) cross ; (5,6) ymm1 ---- */
    /* (1,2) on ymm0 */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2
    vpermq     $0xB1, %ymm2, %ymm2
    vpcmpgtq   %ymm2, %ymm0, %ymm3
    vblendvpd  %ymm3, %ymm2, %ymm0, %ymm4
    vblendvpd  %ymm3, %ymm0, %ymm2, %ymm5
    vblendpd   $0x02, %ymm4, %ymm0, %ymm0
    vblendpd   $0x04, %ymm5, %ymm0, %ymm0

    /* (3,4) : ymm0 lane3 vs ymm1 lane0 */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2   # ymm2 = [2,3,0,1]
    vpermq     $0x93, %ymm2, %ymm2           # ymm2 lane0 = 3
    vpcmpgtq   %ymm1, %ymm2, %ymm3
    vblendvpd  %ymm3, %ymm1, %ymm2, %ymm4   # min at lane0
    vblendvpd  %ymm3, %ymm2, %ymm1, %ymm5   # max at lane0
    vblendpd   $0x01, %ymm5, %ymm1, %ymm1   # ymm1 lane0 = max
    vperm2i128 $0x01, %ymm4, %ymm4, %ymm2   # min to lane2
    vpermq     $0x93, %ymm2, %ymm2           # min to lane3
    vblendpd   $0x08, %ymm2, %ymm0, %ymm0   # ymm0 lane3 = min

    /* (5,6) on ymm1 */
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2
    vpermq     $0xB1, %ymm2, %ymm2
    vpcmpgtq   %ymm2, %ymm1, %ymm3
    vblendvpd  %ymm3, %ymm2, %ymm1, %ymm4
    vblendvpd  %ymm3, %ymm1, %ymm2, %ymm5
    vblendpd   $0x02, %ymm4, %ymm1, %ymm1
    vblendpd   $0x04, %ymm5, %ymm1, %ymm1

    /* ---- Stage 7: (2,3) in ymm0 high128 ; (4,5) in ymm1 low128 ---- */
    /* (2,3) : sort ymm0 high 128-bit (lanes 2,3) */
    vextracti128 $1, %ymm0, %xmm2
    vpermq       $0x04, %xmm2, %xmm3        # swap lanes 0,1
    vpcmpgtq     %xmm3, %xmm2, %xmm4
    vblendvpd    %xmm4, %xmm3, %xmm2, %xmm5 # min
    vblendvpd    %xmm4, %xmm2, %xmm3, %xmm6 # max
    vblendpd     $0x02, %xmm6, %xmm5, %xmm2 # [min, max]
    vinserti128  $1, %xmm2, %ymm0, %ymm0

    /* (4,5) : sort ymm1 low 128-bit (lanes 0,1) */
    vextracti128 $0, %ymm1, %xmm2
    vpermq       $0x04, %xmm2, %xmm3
    vpcmpgtq     %xmm3, %xmm2, %xmm4
    vblendvpd    %xmm4, %xmm3, %xmm2, %xmm5
    vblendvpd    %xmm4, %xmm2, %xmm3, %xmm6
    vblendpd     $0x02, %xmm6, %xmm5, %xmm2
    vinserti128  $0, %xmm2, %ymm1, %ymm1

    /* ---- Stage 8: (3,4) ymm0 lane3 vs ymm1 lane0 ---- */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2   # ymm2 = [2,3,0,1]
    vpermq     $0x93, %ymm2, %ymm2           # ymm2 lane0 = 3
    vpcmpgtq   %ymm1, %ymm2, %ymm3
    vblendvpd  %ymm3, %ymm1, %ymm2, %ymm4   # min at lane0
    vblendvpd  %ymm3, %ymm2, %ymm1, %ymm5   # max at lane0
    vblendpd   $0x01, %ymm5, %ymm1, %ymm1   # ymm1 lane0 = max
    vperm2i128 $0x01, %ymm4, %ymm4, %ymm2   # min to lane2
    vpermq     $0x93, %ymm2, %ymm2           # min to lane3
    vblendpd   $0x08, %ymm2, %ymm0, %ymm0   # ymm0 lane3 = min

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
