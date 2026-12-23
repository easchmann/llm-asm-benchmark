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

    # --- First phase: sort within each half (4-element sorting networks) ---

    # Comparator (0,1): swap lanes 0 and 1
    vpermq  $0b11100100, %ymm0, %ymm1
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b11110000, %ymm3, %ymm2, %ymm0

    # Comparator (2,3): swap lanes 2 and 3
    vpermq  $0b11100100, %ymm0, %ymm1
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b11110000, %ymm3, %ymm2, %ymm0

    # Comparator (4,5): swap lanes 4 and 5
    vpermq  $0b11100100, %ymm0, %ymm1
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b11110000, %ymm3, %ymm2, %ymm0

    # Comparator (6,7): swap lanes 6 and 7
    vpermq  $0b11100100, %ymm0, %ymm1
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b11110000, %ymm3, %ymm2, %ymm0

    # Comparator (0,2): swap lanes 0 and 2
    vpermq  $0b10110001, %ymm0, %ymm1
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b11001100, %ymm3, %ymm2, %ymm0

    # Comparator (1,3): swap lanes 1 and 3
    vpermq  $0b10110001, %ymm0, %ymm1
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b11001100, %ymm3, %ymm2, %ymm0

    # Comparator (4,6): swap lanes 4 and 6
    vpermq  $0b10110001, %ymm0, %ymm1
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b11001100, %ymm3, %ymm2, %ymm0

    # Comparator (5,7): swap lanes 5 and 7
    vpermq  $0b10110001, %ymm0, %ymm1
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b11001100, %ymm3, %ymm2, %ymm0

    # Comparator (1,2): swap lanes 1 and 2
    vpermq  $0b01001110, %ymm0, %ymm1
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b10101010, %ymm3, %ymm2, %ymm0

    # Comparator (5,6): swap lanes 5 and 6
    vpermq  $0b01001110, %ymm0, %ymm1
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b10101010, %ymm3, %ymm2, %ymm0

    # --- Second phase: merge two sorted halves of 4 (10 comparators) ---

    # Comparator (0,4): cross-lane, use extract/insert
    vextractf128 $1, %ymm0, %xmm1
    vminpd  %xmm1, %xmm0, %xmm2
    vmaxpd  %xmm1, %xmm0, %xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm0

    # Comparator (1,5): cross-lane
    vextractf128 $1, %ymm0, %xmm1
    vpermq  $0b01001110, %xmm1, %xmm1
    vminpd  %xmm1, %xmm0, %xmm2
    vmaxpd  %xmm1, %xmm0, %xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm0

    # Comparator (2,6): cross-lane
    vextractf128 $1, %ymm0, %xmm1
    vpermq  $0b10110001, %xmm1, %xmm1
    vminpd  %xmm1, %xmm0, %xmm2
    vmaxpd  %xmm1, %xmm0, %xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm0

    # Comparator (3,7): cross-lane
    vextractf128 $1, %ymm0, %xmm1
    vpermq  $0b11100100, %xmm1, %xmm1
    vminpd  %xmm1, %xmm0, %xmm2
    vmaxpd  %xmm1, %xmm0, %xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm0

    # Comparator (1,2): in-lane
    vpermq  $0b01001110, %ymm0, %ymm1
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b10101010, %ymm3, %ymm2, %ymm0

    # Comparator (5,6): in-lane
    vpermq  $0b01001110, %ymm0, %ymm1
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b10101010, %ymm3, %ymm2, %ymm0

    # Comparator (2,4): cross-lane
    vextractf128 $1, %ymm0, %xmm1
    vpermq  $0b10110001, %xmm1, %xmm1
    vminpd  %xmm1, %xmm0, %xmm2
    vmaxpd  %xmm1, %xmm0, %xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm0

    # Comparator (3,5): cross-lane
    vextractf128 $1, %ymm0, %xmm1
    vpermq  $0b11100100, %xmm1, %xmm1
    vminpd  %xmm1, %xmm0, %xmm2
    vmaxpd  %xmm1, %xmm0, %xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm0

    # Comparator (2,3): in-lane
    vpermq  $0b10110001, %ymm0, %ymm1
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b11001100, %ymm3, %ymm2, %ymm0

    # Comparator (4,5): in-lane
    vpermq  $0b10110001, %ymm0, %ymm1
    vminpd  %ymm1, %ymm0, %ymm2
    vmaxpd  %ymm1, %ymm0, %ymm3
    vblendpd $0b11001100, %ymm3, %ymm2, %ymm0

    # Comparator (3,4): cross-lane
    vextractf128 $1, %ymm0, %xmm1
    vpermq  $0b11100100, %xmm1, %xmm1
    vminpd  %xmm1, %xmm0, %xmm2
    vmaxpd  %xmm1, %xmm0, %xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm0

    # ---- end sorting network ----

    # Store sorted 8 elements back
    vmovdqu %ymm0, (%rdx)

    addq    $8, %rdx
    subq    $8, %rcx
    jnz     .Lloop

.Ldone:
    vzeroupper
    ret

