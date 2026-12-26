/*
 * sort8.S - Sort groups of 8 long integers in place using AVX2 sorting network.
 *           System V AMD64 ABI, GNU assembler, AT&T syntax.
 *
 * void sort8(long n, long *a);
 *   n: number of elements (positive multiple of 8)
 *   a: array of n long (64-bit signed) integers, sorted in place.
 */

.code64
.section .text
.global sort8
.type sort8, @function

sort8:
    /* Arguments: rdi = n, rsi = a */
    mov     %rdi, %rax
    shr     $3, %rax              # rax = n / 8
    test    %rax, %rax
    jz      .Ldone

    vzeroupper                    # Ensure clean AVX/SSE transition

.Lloop:
    /* Load 8 elements (64 bytes) into two YMM registers */
    vmovdqu (%rsi), %ymm0         # elements 0-3
    vmovdqu 32(%rsi), %ymm1       # elements 4-7

    /* ===== 8-element sorting network (Batcher's bitonic sort) ===== */
    /* Layout: ymm0 = [a0,a1,a2,a3], ymm1 = [a4,a5,a6,a7] */

    /* Stage 1: (0,1), (2,3), (4,5), (6,7) - adjacent pairs within 128-bit lanes */
    vpermq  $0x4E, %ymm0, %ymm2           # swap adjacent: [a1,a0,a3,a2]
    vpminsq %ymm0, %ymm2, %ymm3           # min pairs
    vpmaxsq %ymm0, %ymm2, %ymm0           # max pairs
    vblendpd $0x5, %ymm3, %ymm0, %ymm0    # restore order: [min0,max0,min1,max1]

    vpermq  $0x4E, %ymm1, %ymm2           # [a5,a4,a7,a6]
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm1
    vblendpd $0x5, %ymm3, %ymm1, %ymm1    # [min4,max4,min5,max5]

    /* Stage 2: (0,2), (1,3), (4,6), (5,7) - stride 2 within lanes */
    vpermq  $0xB1, %ymm0, %ymm2           # rotate by 2: [a2,a3,a0,a1]
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vblendpd $0xC, %ymm3, %ymm0, %ymm0    # [min02,min13,max02,max13]

    vpermq  $0xB1, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm1
    vblendpd $0xC, %ymm3, %ymm1, %ymm1    # [min46,min57,max46,max57]

    /* Stage 3: (1,2), (5,6) - adjacent cross-pair within lanes */
    vpermq  $0x27, %ymm0, %ymm2           # swap middle: [a0,a2,a1,a3]
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vblendpd $0x4, %ymm3, %ymm0, %ymm0    # [a0,min12,max12,a3]

    vpermq  $0x27, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm1
    vblendpd $0x4, %ymm3, %ymm1, %ymm1    # [a4,min56,max56,a7]

    /* Stage 4: (0,4), (1,5), (2,6), (3,7) - cross register, same index */
    vpminsq %ymm0, %ymm1, %ymm2
    vpmaxsq %ymm0, %ymm1, %ymm3
    vmovdqa %ymm2, %ymm0
    vmovdqa %ymm3, %ymm1

    /* Stage 5: (2,4), (3,5) - ymm0[2,3] with ymm1[0,1] */
    vpermq  $0xB1, %ymm1, %ymm2           # ymm2 = [a6,a7,a4,a5]
    vpminsq %ymm0, %ymm2, %ymm3           # mins
    vpmaxsq %ymm0, %ymm2, %ymm4           # maxs
    vblendpd $0xC, %ymm0, %ymm3, %ymm0    # ymm0[0,1] kept, ymm0[2,3] = mins[2,3]
    vpermq  $0xB1, %ymm4, %ymm5           # ymm5 = [max24,max35,max06,max17]
    vblendpd $0x3, %ymm5, %ymm1, %ymm1    # ymm1[0,1] = maxs[2,3], ymm1[2,3] kept

    /* Stage 6: (1,2), (3,4), (5,6) */
    /* (1,2) in ymm0 */
    vpermq  $0x27, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vblendpd $0x4, %ymm3, %ymm0, %ymm0

    /* (5,6) in ymm1 */
    vpermq  $0x27, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm1
    vblendpd $0x4, %ymm3, %ymm1, %ymm1

    /* (3,4): ymm0[3] with ymm1[0] - cross register adjacent */
    vextracti128 $1, %ymm0, %xmm2         # xmm2 = ymm0[2,3] = [a2,a3]
    vextracti128 $0, %ymm1, %xmm3         # xmm3 = ymm1[0,1] = [a4,a5]
    vpextrq    $1, %xmm2, %r8             # r8 = a3
    vmovq      %xmm3, %r9                 # r9 = a4 (low 64 bits of xmm3)
    cmp        %r8, %r9
    mov        %r9, %r10
    cmovg      %r8, %r9                   # r9 = min(a3,a4)
    cmovg      %r10, %r8                  # r8 = max(a3,a4)
    vpinsrq    $1, %r9, %xmm2, %xmm2      # xmm2[1] = min
    vpinsrq    $0, %r8, %xmm3, %xmm3      # xmm3[0] = max
    vinserti128  $1, %xmm2, %ymm0, %ymm0  # ymm0[2,3] = xmm2
    vinserti128  $0, %xmm3, %ymm1, %ymm1  # ymm1[0,1] = xmm3

    /* Stage 7: (2,3), (4,5) - within each register high/low lanes */
    /* (2,3) in ymm0: elements at positions 2,3 */
    vextracti128 $1, %ymm0, %xmm2         # xmm2 = [a2,a3]
    vpextrq    $0, %xmm2, %r8             # r8 = a2
    vpextrq    $1, %xmm2, %r9             # r9 = a3
    cmp        %r8, %r9
    mov        %r9, %r10
    cmovg      %r8, %r9                   # r9 = min
    cmovg      %r10, %r8                  # r8 = max
    vpinsrq    $0, %r9, %xmm2, %xmm2
    vpinsrq    $1, %r8, %xmm2, %xmm2
    vinserti128  $1, %xmm2, %ymm0, %ymm0

    /* (4,5) in ymm1: elements at positions 0,1 */
    vextracti128 $0, %ymm1, %xmm2         # xmm2 = [a4,a5]
    vpextrq    $0, %xmm2, %r8
    vpextrq    $1, %xmm2, %r9
    cmp        %r8, %r9
    mov        %r9, %r10
    cmovg      %r8, %r9
    cmovg      %r10, %r8
    vpinsrq    $0, %r9, %xmm2, %xmm2
    vpinsrq    $1, %r8, %xmm2, %xmm2
    vinserti128  $0, %xmm2, %ymm1, %ymm1

    /* Stage 8: (3,4) - ymm0[3] with ymm1[0] */
    vextracti128 $1, %ymm0, %xmm2         # xmm2 = ymm0[2,3]
    vextracti128 $0, %ymm1, %xmm3         # xmm3 = ymm1[0,1]
    vpextrq    $1, %xmm2, %r8             # r8 = a3
    vmovq      %xmm3, %r9                 # r9 = a4
    cmp        %r8, %r9
    mov        %r9, %r10
    cmovg      %r8, %r9
    cmovg      %r10, %r8
    vpinsrq    $1, %r9, %xmm2, %xmm2
    vpinsrq    $0, %r8, %xmm3, %xmm3
    vinserti128  $1, %xmm2, %ymm0, %ymm0
    vinserti128  $0, %xmm3, %ymm1, %ymm1

    /* Store sorted elements back */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    /* Next group */
    add     $64, %rsi
    dec     %rax
    jnz     .Lloop

.Ldone:
    vzeroupper
    ret

.size sort8, .-sort8
