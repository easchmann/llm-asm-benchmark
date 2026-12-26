    .text

    # Compare-exchange a four-qword vector with a permuted copy of itself.
    # YMM2 = permuted partner P, YMM3 = comparison mask, YMM4 = swap bits,
    # YMM5 = lane-wise minima. YMM2 is finally replaced by the maxima.
    # The VPBLENDD mask selects each 64-bit lane as two 32-bit lanes.
    .macro CE_PERM reg, perm, blend
    vpermq      $\perm, \reg, %ymm2
    vpcmpgtq    %ymm2, \reg, %ymm3       # mask: original X > P
    vpxor       %ymm2, \reg, %ymm4
    vpand       %ymm3, %ymm4, %ymm4      # S = (X ^ P) & mask
    vpxor       %ymm4, \reg, %ymm5       # L = X ^ S (minima)
    vpxor       %ymm4, %ymm2, %ymm2      # H = P ^ S (maxima)
    vpblendd    $\blend, %ymm2, %ymm5, \reg
    .endm

    .p2align 4
    .globl sort8
    .type sort8, @function
sort8:
    movq        %rdi, %rcx
    shrq        $3, %rcx                 # number of complete groups
    jz          .Lsort8_epilogue

.Lsort8_group_loop:
    vmovdqu     (%rsi), %ymm0            # elements 0..3
    vmovdqu     32(%rsi), %ymm1          # elements 4..7

    # Stage 1: adjacent pairs, ascending then descending in each register.
    # Partner order [1,0,3,2], output pattern (L,H,H,L).
    CE_PERM     %ymm0, 0xb1, 0x3c
    CE_PERM     %ymm1, 0xb1, 0x3c

    # Stage 2: distance-two compare-exchanges.
    # Partner order [2,3,0,1].
    CE_PERM     %ymm0, 0x4e, 0xf0        # (L,L,H,H)
    CE_PERM     %ymm1, 0x4e, 0x0f        # (H,H,L,L)

    # Stage 3: finish A ascending and B descending.
    CE_PERM     %ymm0, 0xb1, 0xcc        # (L,H,L,H)
    CE_PERM     %ymm1, 0xb1, 0x33        # (H,L,H,L)

    # Stage 4: A = min(A,B), B = max(A,B), lane by lane.
    vpcmpgtq    %ymm1, %ymm0, %ymm3
    vpxor       %ymm1, %ymm0, %ymm4
    vpand       %ymm3, %ymm4, %ymm4
    vpxor       %ymm4, %ymm0, %ymm0
    vpxor       %ymm4, %ymm1, %ymm1

    # Stages 5 and 6: sort both four-element halves ascending.
    CE_PERM     %ymm0, 0x4e, 0xf0
    CE_PERM     %ymm1, 0x4e, 0xf0
    CE_PERM     %ymm0, 0xb1, 0xcc
    CE_PERM     %ymm1, 0xb1, 0xcc

    vmovdqu     %ymm0, (%rsi)
    vmovdqu     %ymm1, 32(%rsi)

    addq        $64, %rsi
    decq        %rcx
    jnz         .Lsort8_group_loop

.Lsort8_epilogue:
    vzeroupper
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
