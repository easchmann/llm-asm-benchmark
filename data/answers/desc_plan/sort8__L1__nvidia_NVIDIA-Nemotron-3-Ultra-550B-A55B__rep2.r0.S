.section .text
.align 16
.globl sort8
.type sort8, @function
sort8:
    # rdi = n (number of elements, multiple of 8)
    # rsi = a (pointer to array of long)
    mov     %rdi, %rcx
    shr     $3, %rcx                 # rcx = n / 8 (number of groups)
    test    %rcx, %rcx
    jz      .Lend

.Lloop:
    # Load 8 elements (64 bytes) into ymm0 (first 4) and ymm1 (next 4)
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # ==== Sort first 4 elements (ymm0) ====
    # Comparators (0,1) and (2,3)
    vpermq  $0xB1, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm4
    vblendpd $0xA, %ymm3, %ymm4, %ymm0
    # Comparators (0,2) and (1,3)
    vpermq  $0x4E, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm4
    vblendpd $0xC, %ymm3, %ymm4, %ymm0
    # Comparator (1,2)
    vpermq  $0xD4, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm4
    vblendpd $0x4, %ymm3, %ymm4, %ymm0

    # ==== Sort second 4 elements (ymm1) ====
    vpermq  $0xB1, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm4
    vblendpd $0xA, %ymm3, %ymm4, %ymm1
    vpermq  $0x4E, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm4
    vblendpd $0xC, %ymm3, %ymm4, %ymm1
    vpermq  $0xD4, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm4
    vblendpd $0x4, %ymm3, %ymm4, %ymm1

    # ==== Merge the two sorted halves (odd-even merge) ====
    # Step 1: (0,4), (1,5), (2,6), (3,7)
    vpminsq %ymm0, %ymm1, %ymm2
    vpmaxsq %ymm0, %ymm1, %ymm3
    vmovdqa %ymm2, %ymm0
    vmovdqa %ymm3, %ymm1

    # Step 2: (0,2), (1,3) in ymm0 and (4,6), (5,7) in ymm1
    vpermq  $0x4E, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm4
    vblendpd $0xC, %ymm3, %ymm4, %ymm0
    vpermq  $0x4E, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm4
    vblendpd $0xC, %ymm3, %ymm4, %ymm1

    # Step 3: (1,2), (3,4), (5,6)
    # (1,2) in ymm0
    vpermq  $0xD4, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm4
    vblendpd $0x4, %ymm3, %ymm4, %ymm0
    # (5,6) in ymm1
    vpermq  $0xD4, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm4
    vblendpd $0x4, %ymm3, %ymm4, %ymm1
    # (3,4) cross
    vpermq  $0x03, %ymm0, %ymm2
    vpminsq %ymm2, %ymm1, %ymm4
    vpmaxsq %ymm2, %ymm1, %ymm5
    vpermq  $0x00, %ymm4, %ymm2
    vblendpd $0x8, %ymm0, %ymm2, %ymm0
    vblendpd $0x1, %ymm1, %ymm5, %ymm1

    # Step 4: (2,3), (4,5)
    # (2,3) in ymm0
    vpermq  $0xBC, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm4
    vblendpd $0x8, %ymm3, %ymm4, %ymm0
    # (4,5) in ymm1
    vpermq  $0xE1, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm4
    vblendpd $0x2, %ymm3, %ymm4, %ymm1

    # Step 5: (3,4) cross
    vpermq  $0x03, %ymm0, %ymm2
    vpminsq %ymm2, %ymm1, %ymm4
    vpmaxsq %ymm2, %ymm1, %ymm5
    vpermq  $0x00, %ymm4, %ymm2
    vblendpd $0x8, %ymm0, %ymm2, %ymm0
    vblendpd $0x1, %ymm1, %ymm5, %ymm1

    # Store sorted 8 elements back
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    addq    $64, %rsi                # advance to next group (8 * 8 bytes)
    decq    %rcx
    jnz     .Lloop

.Lend:
    ret
.size sort8, .-sort8
