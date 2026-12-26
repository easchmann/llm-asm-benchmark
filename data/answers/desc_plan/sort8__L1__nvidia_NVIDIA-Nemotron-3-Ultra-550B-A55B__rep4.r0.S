.section .rodata
.align 32
mask_even_odd:   .quad 0, -1, 0, -1
mask_lane1:      .quad 0, -1, 0, 0
mask_lane2:      .quad 0, 0, -1, 0
mask_lane3:      .quad 0, 0, 0, -1
mask_high128:    .quad 0, 0, -1, -1

.section .text
.globl sort8
.type sort8, @function
sort8:
    # rdi = n (multiple of 8), rsi = a (long*)
    mov     %rdi, %rcx
    shr     $3, %rcx              # rcx = n / 8 (group count)
    test    %rcx, %rcx
    jz      .Ldone

    # Load constant masks into vector registers (caller-saved, so free to use)
    vmovdqa mask_even_odd(%rip),  %ymm5
    vmovdqa mask_lane1(%rip),     %ymm9
    vmovdqa mask_lane2(%rip),     %ymm6
    vmovdqa mask_lane3(%rip),     %ymm7
    vmovdqa mask_high128(%rip),   %ymm8

.Lloop:
    # Load 8 elements (64 bytes) into ymm0 (first 4) and ymm1 (next 4)
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # ------------------------------------------------------------
    # Stage 1: sort pairs (0,1) (2,3) in ymm0; (4,5) (6,7) in ymm1
    # ------------------------------------------------------------
    # ymm0
    vpermq      $0xB1, %ymm0, %ymm2           # swap adjacent in each 128-bit lane
    vpcmpgtq    %ymm0, %ymm2, %ymm4           # mask = (ymm0 > ymm2)
    vblendvpd   %ymm4, %ymm2, %ymm0, %ymm3    # ymm3 = min
    vblendvpd   %ymm4, %ymm0, %ymm2, %ymm2    # ymm2 = max
    vblendvpd   %ymm5, %ymm2, %ymm3, %ymm0    # interleave min/max -> sorted pairs

    # ymm1
    vpermq      $0xB1, %ymm1, %ymm3
    vpcmpgtq    %ymm1, %ymm3, %ymm4
    vblendvpd   %ymm4, %ymm3, %ymm1, %ymm3    # ymm3 = min
    vblendvpd   %ymm4, %ymm1, %ymm3, %ymm3    # ymm3 = max (wait, need original ymm1 for max)
    # Fix: use temp for min
    vblendvpd   %ymm4, %ymm3, %ymm1, %ymm2    # ymm2 = min
    vblendvpd   %ymm4, %ymm1, %ymm3, %ymm3    # ymm3 = max
    vblendvpd   %ymm5, %ymm3, %ymm2, %ymm1    # interleave

    # ------------------------------------------------------------
    # Stage 2: sort pairs (0,2) (1,3) in ymm0; (4,6) (5,7) in ymm1
    # ------------------------------------------------------------
    # ymm0
    vperm2i128  $0x01, %ymm0, %ymm0, %ymm2    # swap 128-bit lanes
    vpcmpgtq    %ymm0, %ymm2, %ymm4
    vblendvpd   %ymm4, %ymm2, %ymm0, %ymm3    # min
    vblendvpd   %ymm4, %ymm0, %ymm2, %ymm2    # max
    vperm2i128  $0x20, %ymm3, %ymm2, %ymm0    # low from min, high from max

    # ymm1
    vperm2i128  $0x01, %ymm1, %ymm1, %ymm2
    vpcmpgtq    %ymm1, %ymm2, %ymm4
    vblendvpd   %ymm4, %ymm2, %ymm1, %ymm3
    vblendvpd   %ymm4, %ymm1, %ymm2, %ymm2
    vperm2i128  $0x20, %ymm3, %ymm2, %ymm1

    # ------------------------------------------------------------
    # Stage 3: sort pairs (1,2) in ymm0; (5,6) in ymm1
    # ------------------------------------------------------------
    # ymm0: compare-swap lane1 and lane2
    vperm2i128  $0x01, %ymm0, %ymm0, %ymm2    # [2,3,0,1]
    vpermq      $0xEE, %ymm2, %ymm2           # [3,2,1,0] -> lane1 = element2
    vpcmpgtq    %ymm0, %ymm2, %ymm4           # compare lane1 (elem1 vs elem2)
    vblendvpd   %ymm4, %ymm2, %ymm0, %ymm3    # min at lane1
    vblendvpd   %ymm4, %ymm0, %ymm2, %ymm2    # max at lane1
    vblendvpd   %ymm9, %ymm3, %ymm0, %ymm0    # write min to ymm0 lane1 (mask_lane1)
    # move max from ymm2 lane1 to ymm0 lane2
    vperm2i128  $0x10, %ymm2, %ymm2, %ymm3    # [1,0,3,MAX]
    vpermq      $0xEE, %ymm3, %ymm3           # [0,1,MAX,3] -> lane2 = MAX
    vblendvpd   %ymm6, %ymm3, %ymm0, %ymm0    # write max to ymm0 lane2 (mask_lane2)

    # ymm1: compare-swap lane1 and lane2 (elements 5,6)
    vperm2i128  $0x01, %ymm1, %ymm1, %ymm2
    vpermq      $0xEE, %ymm2, %ymm2
    vpcmpgtq    %ymm1, %ymm2, %ymm4
    vblendvpd   %ymm4, %ymm2, %ymm1, %ymm3
    vblendvpd   %ymm4, %ymm1, %ymm2, %ymm2
    vblendvpd   %ymm9, %ymm3, %ymm1, %ymm1
    vperm2i128  $0x10, %ymm2, %ymm2, %ymm3
    vpermq      $0xEE, %ymm3, %ymm3
    vblendvpd   %ymm6, %ymm3, %ymm1, %ymm1

    # ------------------------------------------------------------
    # Stage 4: sort pairs (0,4) (1,5) (2,6) (3,7) cross registers
    # ------------------------------------------------------------
    vpcmpgtq    %ymm0, %ymm1, %ymm4
    vblendvpd   %ymm4, %ymm1, %ymm0, %ymm2    # min
    vblendvpd   %ymm4, %ymm0, %ymm1, %ymm3    # max
    vmovdqa     %ymm2, %ymm0
    vmovdqa     %ymm3, %ymm1

    # ------------------------------------------------------------
    # Stage 5: sort pairs (2,4) (3,5) -> ymm0[2,3] vs ymm1[0,1]
    # ------------------------------------------------------------
    vperm2i128  $0x10, %ymm1, %ymm1, %ymm2    # ymm2 = [6,7,4,5] (lanes 2,3 = 4,5)
    vpcmpgtq    %ymm0, %ymm2, %ymm4
    vblendvpd   %ymm4, %ymm2, %ymm0, %ymm3    # min in high lanes
    vblendvpd   %ymm4, %ymm0, %ymm2, %ymm2    # max in high lanes
    vmovdqa     %ymm3, %ymm0                  # ymm0 gets mins (low lanes unchanged)
    vperm2i128  $0x10, %ymm2, %ymm2, %ymm1    # ymm1 = [max4,max5,6,7]

    # ------------------------------------------------------------
    # Stage 6: sort pairs (1,2) (3,4) (5,6)
    # ------------------------------------------------------------
    # (1,2) on ymm0
    vperm2i128  $0x01, %ymm0, %ymm0, %ymm2
    vpermq      $0xEE, %ymm2, %ymm2
    vpcmpgtq    %ymm0, %ymm2, %ymm4
    vblendvpd   %ymm4, %ymm2, %ymm0, %ymm3
    vblendvpd   %ymm4, %ymm0, %ymm2, %ymm2
    vblendvpd   %ymm9, %ymm3, %ymm0, %ymm0
    vperm2i128  $0x10, %ymm2, %ymm2, %ymm3
    vpermq      $0xEE, %ymm3, %ymm3
    vblendvpd   %ymm6, %ymm3, %ymm0, %ymm0

    # (5,6) on ymm1
    vperm2i128  $0x01, %ymm1, %ymm1, %ymm2
    vpermq      $0xEE, %ymm2, %ymm2
    vpcmpgtq    %ymm1, %ymm2, %ymm4
    vblendvpd   %ymm4, %ymm2, %ymm1, %ymm3
    vblendvpd   %ymm4, %ymm1, %ymm2, %ymm2
    vblendvpd   %ymm9, %ymm3, %ymm1, %ymm1
    vperm2i128  $0x10, %ymm2, %ymm2, %ymm3
    vpermq      $0xEE, %ymm3, %ymm3
    vblendvpd   %ymm6, %ymm3, %ymm1, %ymm1

    # (3,4) cross: ymm0[3] vs ymm1[0]
    vperm2i128  $0x01, %ymm1, %ymm1, %ymm2    # [6,7,4,5]
    vpermq      $0xEE, %ymm2, %ymm2           # [7,6,5,4] -> lane3 = elem4
    vpcmpgtq    %ymm0, %ymm2, %ymm4
    vblendvpd   %ymm4, %ymm2, %ymm0, %ymm3    # min at lane3
    vblendvpd   %ymm4, %ymm0, %ymm2, %ymm2    # max at lane3
    vblendvpd   %ymm7, %ymm3, %ymm0, %ymm0    # write min to ymm0 lane3
    # move max from ymm2 lane3 to ymm1 lane0
    vpermq      $0xEE, %ymm2, %ymm2           # [6,7,4,MAX] -> lane2 = MAX
    vperm2i128  $0x10, %ymm2, %ymm2, %ymm1    # [MAX,5,6,7] -> ymm1 lane0 = MAX

    # ------------------------------------------------------------
    # Stage 7: sort pairs (2,3) in ymm0; (4,5) in ymm1 (same as Stage 1)
    # ------------------------------------------------------------
    # ymm0
    vpermq      $0xB1, %ymm0, %ymm2
    vpcmpgtq    %ymm0, %ymm2, %ymm4
    vblendvpd   %ymm4, %ymm2, %ymm0, %ymm3
    vblendvpd   %ymm4, %ymm0, %ymm2, %ymm2
    vblendvpd   %ymm5, %ymm2, %ymm3, %ymm0

    # ymm1
    vpermq      $0xB1, %ymm1, %ymm2
    vpcmpgtq    %ymm1, %ymm2, %ymm4
    vblendvpd   %ymm4, %ymm2, %ymm1, %ymm3
    vblendvpd   %ymm4, %ymm1, %ymm2, %ymm2
    vblendvpd   %ymm5, %ymm2, %ymm3, %ymm1

    # ------------------------------------------------------------
    # Stage 8: sort pair (3,4) cross: ymm0[3] vs ymm1[0]
    # ------------------------------------------------------------
    vperm2i128  $0x01, %ymm1, %ymm1, %ymm2
    vpermq      $0xEE, %ymm2, %ymm2
    vpcmpgtq    %ymm0, %ymm2, %ymm4
    vblendvpd   %ymm4, %ymm2, %ymm0, %ymm3
    vblendvpd   %ymm4, %ymm0, %ymm2, %ymm2
    vblendvpd   %ymm7, %ymm3, %ymm0, %ymm0
    vpermq      $0xEE, %ymm2, %ymm2
    vperm2i128  $0x10, %ymm2, %ymm2, %ymm1

    # Store sorted 8 elements back
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    add     $64, %rsi
    dec     %rcx
    jnz     .Lloop

.Ldone:
    vzeroupper
    ret
.size sort8, .-sort8
