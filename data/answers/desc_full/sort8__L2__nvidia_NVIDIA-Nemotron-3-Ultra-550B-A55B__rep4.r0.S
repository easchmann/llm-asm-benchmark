.section .text
.globl sort8
.type sort8, @function
sort8:
    mov %rdi, %rcx          # n
    shr $3, %rcx            # n / 8
    test %rcx, %rcx
    jz .Lend

.Lloop:
    # Load 8 longs (64 bytes) into YMM0 (first 4) and YMM1 (last 4)
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # Stage 1: (0,1) (2,3) in YMM0; (4,5) (6,7) in YMM1
    vpermq $0xB1, %ymm0, %ymm2
    vpmaxsq %ymm2, %ymm0, %ymm3
    vpminssq %ymm2, %ymm0, %ymm4
    vblendpd $0xA, %ymm4, %ymm3, %ymm0

    vpermq $0xB1, %ymm1, %ymm2
    vpmaxsq %ymm2, %ymm1, %ymm3
    vpminssq %ymm2, %ymm1, %ymm4
    vblendpd $0xA, %ymm4, %ymm3, %ymm1

    # Stage 2: (0,2) (1,3) in YMM0; (4,6) (5,7) in YMM1
    vpermq $0x4E, %ymm0, %ymm2
    vpmaxsq %ymm2, %ymm0, %ymm3
    vpminssq %ymm2, %ymm0, %ymm4
    vblendpd $0xC, %ymm4, %ymm3, %ymm0

    vpermq $0x4E, %ymm1, %ymm2
    vpmaxsq %ymm2, %ymm1, %ymm3
    vpminssq %ymm2, %ymm1, %ymm4
    vblendpd $0xC, %ymm4, %ymm3, %ymm1

    # Stage 3: (1,2) in YMM0; (5,6) in YMM1
    vpermq $0xD4, %ymm0, %ymm2
    vpmaxsq %ymm2, %ymm0, %ymm3
    vpminssq %ymm2, %ymm0, %ymm4
    vblendpd $0x4, %ymm4, %ymm3, %ymm0

    vpermq $0xD4, %ymm1, %ymm2
    vpmaxsq %ymm2, %ymm1, %ymm3
    vpminssq %ymm2, %ymm1, %ymm4
    vblendpd $0x4, %ymm4, %ymm3, %ymm1

    # Stage 4: (0,4) (1,5) (2,6) (3,7) - Cross register, aligned lanes
    vpmaxsq %ymm1, %ymm0, %ymm2
    vpminssq %ymm1, %ymm0, %ymm3
    vmovdqa %ymm3, %ymm0      # YMM0 = Min
    vmovdqa %ymm2, %ymm1      # YMM1 = Max

    # Stage 5: (2,4) (3,5) - Cross register, YMM0[2,3] vs YMM1[0,1]
    vpermq $0x4E, %ymm0, %ymm2        # YMM2 = [2,3,0,1]
    vpmaxsq %ymm1, %ymm2, %ymm3       # Max in lanes 0,1
    vpminssq %ymm1, %ymm2, %ymm4      # Min in lanes 0,1
    vpermq $0x4E, %ymm4, %ymm4        # Align Min to lanes 2,3
    vblendpd $0xC, %ymm0, %ymm4, %ymm0 # YMM0[2,3] = Min
    vblendpd $0x3, %ymm1, %ymm3, %ymm1 # YMM1[0,1] = Max

    # Stage 6a: (1,2) in YMM0
    vpermq $0xD4, %ymm0, %ymm2
    vpmaxsq %ymm2, %ymm0, %ymm3
    vpminssq %ymm2, %ymm0, %ymm4
    vblendpd $0x4, %ymm4, %ymm3, %ymm0

    # Stage 6b: (5,6) in YMM1
    vpermq $0xD4, %ymm1, %ymm2
    vpmaxsq %ymm2, %ymm1, %ymm3
    vpminssq %ymm2, %ymm1, %ymm4
    vblendpd $0x4, %ymm4, %ymm3, %ymm1

    # Stage 6c: (3,4) Cross - YMM0[3] vs YMM1[0]
    vpermq $0x93, %ymm0, %ymm2        # YMM2 = [3,0,1,2]
    vpmaxsq %ymm1, %ymm2, %ymm3
    vpminssq %ymm1, %ymm2, %ymm4
    vblendpd $0x1, %ymm2, %ymm4, %ymm5 # YMM5 = [Min, 0,1,2]
    vpermq $0x39, %ymm5, %ymm0         # YMM0 = [0,1,2,Min]
    vblendpd $0x1, %ymm1, %ymm3, %ymm1 # YMM1[0] = Max

    # Stage 7a: (2,3) in YMM0
    vpermq $0xBC, %ymm0, %ymm2
    vpmaxsq %ymm2, %ymm0, %ymm3
    vpminssq %ymm2, %ymm0, %ymm4
    vblendpd $0x8, %ymm4, %ymm3, %ymm0

    # Stage 7b: (4,5) in YMM1 (lanes 0,1)
    vpermq $0xE1, %ymm1, %ymm2
    vpmaxsq %ymm2, %ymm1, %ymm3
    vpminssq %ymm2, %ymm1, %ymm4
    vblendpd $0x2, %ymm4, %ymm3, %ymm1

    # Stage 8: (3,4) Cross - YMM0[3] vs YMM1[0]
    vpermq $0x93, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm2, %ymm3
    vpminssq %ymm1, %ymm2, %ymm4
    vblendpd $0x1, %ymm2, %ymm4, %ymm5
    vpermq $0x39, %ymm5, %ymm0
    vblendpd $0x1, %ymm1, %ymm3, %ymm1

    # Store back
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    add $64, %rsi
    dec %rcx
    jnz .Lloop

.Lend:
    ret
.size sort8, .-sort8
