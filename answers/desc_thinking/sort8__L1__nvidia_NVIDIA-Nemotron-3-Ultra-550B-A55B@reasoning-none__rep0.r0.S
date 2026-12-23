.section .text
.global sort8
.type sort8, @function

# void sort8(long n, long *a)
# n in %rdi, a in %rsi
# n is a positive multiple of 8
sort8:
    testq   %rdi, %rdi
    jz      .Ldone

    movq    %rdi, %rcx        # loop counter (elements remaining)
    movq    %rsi, %rdx        # current pointer

.Lloop:
    # Load 8 elements (64 bytes) from memory
    vmovdqu (%rdx), %ymm0

    # ---- Sorting network for 8 elements (19 comparators) ----
    # We use a sequence of VMAXPD/VMINPD pairs to implement comparators.
    # Lane indices in YMM (each lane 64-bit): 0 1 2 3 | 4 5 6 7
    # low 128 bits = lanes 0-3, high 128 bits = lanes 4-7

    # Stage 1
    vpermq  $0b11100100, %ymm0, %ymm1     # swap pairs: 0<->1, 2<->3, 4<->5, 6<->7
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b11110000, %ymm3, %ymm2, %ymm0   # now each pair sorted: min in even lane, max in odd

    # Stage 2
    vpermq  $0b10110001, %ymm0, %ymm1     # swap within 4-lane groups: 0<->2, 1<->3, 4<->6, 5<->7
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b11001100, %ymm3, %ymm2, %ymm0

    # Stage 3
    vpermq  $0b01001110, %ymm0, %ymm1     # swap 1<->2, 5<->6
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b10101010, %ymm3, %ymm2, %ymm0

    # Stage 4
    vpermq  $0b10110001, %ymm0, %ymm1     # swap 0<->2, 1<->3, 4<->6, 5<->7
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b11001100, %ymm3, %ymm2, %ymm0

    # Stage 5
    vpermq  $0b01001110, %ymm0, %ymm1     # swap 1<->2, 5<->6
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b10101010, %ymm3, %ymm2, %ymm0

    # Stage 6 (merge two sorted halves of 4)
    vextractf128 $1, %ymm0, %xmm1         # high half
    vminpd  %xmm1, %xmm0, %xmm2
    vmaxpd  %xmm1, %xmm0, %xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm0   # now low=min(low,high), high=max(low,high)

    vpermq  $0b01001110, %ymm0, %ymm1     # swap 1<->2, 5<->6 (cross-lane boundary 3/4)
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b10101010, %ymm3, %ymm2, %ymm0

    vpermq  $0b10110001, %ymm0, %ymm1     # swap 0<->2, 1<->3, 4<->6, 5<->7
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b11001100, %ymm3, %ymm2, %ymm0

    vpermq  $0b01001110, %ymm0, %ymm1     # swap 1<->2, 5<->6
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b10101010, %ymm3, %ymm2, %ymm0
    # ---- end sorting network ----

    # Store sorted 8 elements back
    vmovdqu %ymm0, (%rdx)

    addq    $8, %rdx
    subq    $8, %rcx
    jnz     .Lloop

.Ldone:
    vzeroupper
    ret
