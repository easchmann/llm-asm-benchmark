.section .text
.global sort8
.type sort8, @function
sort8:
    .cfi_startproc
    testq   %rdi, %rdi
    jle     .Lend

    movq    %rsi, %r8          # r8 = a (base pointer)
    movq    %rdi, %rcx         # rcx = n (remaining count)
    shrq    $3, %rcx           # rcx = n / 8 (number of groups)

.Lgroup_loop:
    # Load 8 longs (64 bytes) into three YMM registers:
    #   ymm0 = a[0..3]   (low  256 bits)
    #   ymm1 = a[4..7]   (high 256 bits)
    #   ymm2 = duplicate of ymm1 (will become the high lane after first blend)
    vmovdqu (%r8), %ymm0
    vmovdqu 32(%r8), %ymm1
    vmovdqa %ymm1, %ymm2

    # ------------------------------------------------------------
    # Step 1: sort low  4 elements (a[0..3])
    #         sort high 4 elements (a[4..7])  -- in ymm2
    # ------------------------------------------------------------
    # sort4(ymm0)
    vmovdqa     %ymm0, %ymm3
    vpermq      $0x4e, %ymm0, %ymm4        # swap 0<->1, 2<->3
    vmaxpd      %ymm0, %ymm4, %ymm5        # max pairs
    vminpd      %ymm0, %ymm4, %ymm0        # min pairs
    vpermq      $0xb1, %ymm0, %ymm4        # cross pairs
    vmaxpd      %ymm0, %ymm4, %ymm5
    vminpd      %ymm0, %ymm4, %ymm0
    vpermq      $0x4e, %ymm0, %ymm4        # adjacent pairs
    vmaxpd      %ymm0, %ymm4, %ymm5
    vminpd      %ymm0, %ymm4, %ymm0        # ymm0 = sorted low4

    # sort4(ymm2)  (high4)
    vmovdqa     %ymm2, %ymm3
    vpermq      $0x4e, %ymm2, %ymm4
    vmaxpd      %ymm2, %ymm4, %ymm5
    vminpd      %ymm2, %ymm4, %ymm2
    vpermq      $0xb1, %ymm2, %ymm4
    vmaxpd      %ymm2, %ymm4, %ymm5
    vminpd      %ymm2, %ymm4, %ymm2
    vpermq      $0x4e, %ymm2, %ymm4
    vmaxpd      %ymm2, %ymm4, %ymm5
    vminpd      %ymm2, %ymm4, %ymm2        # ymm2 = sorted high4

    # ------------------------------------------------------------
    # Merge the two sorted halves into one sorted 8-element array
    # ------------------------------------------------------------
    # 1) Merge pairs with distance 4
    #    Compare low[i] with high[i] for i=0..3
    vmovdqa     %ymm0, %ymm3               # low
    vmovdqa     %ymm2, %ymm4               # high
    vmaxpd      %ymm3, %ymm4, %ymm5        # max(low,high)
    vminpd      %ymm3, %ymm4, %ymm0        # min(low,high)
    vmovdqa     %ymm5, %ymm2               # ymm2 = max, ymm0 = min

    # 2) Merge pairs with distance 2 (inside each 128-bit lane)
    #    Need to cross the 128-bit boundary -> use vpermpd to swap
    #    elements 1<->3 inside each lane (indices 0,1,2,3 -> 0,3,2,1)
    vpermpd     $0x4e, %ymm0, %ymm3        # ymm0 permuted
    vpermpd     $0x4e, %ymm2, %ymm4        # ymm2 permuted
    vmaxpd      %ymm3, %ymm4, %ymm5
    vminpd      %ymm3, %ymm4, %ymm0
    vmovdqa     %ymm5, %ymm2

    # 3) Merge adjacent pairs (distance 1)
    vpermpd     $0xb1, %ymm0, %ymm3
    vpermpd     $0xb1, %ymm2, %ymm4
    vmaxpd      %ymm3, %ymm4, %ymm5
    vminpd      %ymm3, %ymm4, %ymm0
    vmovdqa     %ymm5, %ymm2

    # ymm0 = global min4, ymm2 = global max4, but max4 is in reverse order
    # Reverse ymm2 (swap 0<->3, 1<->2 in each lane)
    vpermpd     $0x1b, %ymm2, %ymm2

    # Store results
    vmovdqu %ymm0, (%r8)
    vmovdqu %ymm2, 32(%r8)

    addq    $64, %r8
    decq    %rcx
    jne     .Lgroup_loop

.Lend:
    vzeroupper
    ret
    .cfi_endproc
.size sort8, .-sort8
