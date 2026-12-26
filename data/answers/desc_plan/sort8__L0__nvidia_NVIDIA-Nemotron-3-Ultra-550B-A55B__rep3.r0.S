.section .text
.globl sort8
.type sort8, @function

# void sort8(long n, long *a)
# n in %rdi, a in %rsi
# n is a positive multiple of 8.
sort8:
    mov     %rdi, %rcx            # chunk counter
    shr     $3, %rcx              # rcx = n / 8
    test    %rcx, %rcx
    jz      .Lexit

.Lchunk_loop:
    # Load 8 elements (64 bytes) into two YMM registers
    vmovdqu (%rsi), %ymm0         # indices 0..3
    vmovdqu 32(%rsi), %ymm1       # indices 4..7

    # ------------------------------------------------------------
    # Stage 1: {0,1}, {2,3}, {4,5}, {6,7}  (adjacent pairs)
    # ------------------------------------------------------------
    # ymm0
    vmovdqa     %ymm0, %ymm2
    vpermq      $0xB1, %ymm2, %ymm2          # swap lanes (0<->1, 2<->3)
    vpminsq     %ymm2, %ymm0, %ymm3
    vpmaxsq     %ymm2, %ymm0, %ymm4
    vpblendq    $0xA, %ymm4, %ymm3, %ymm0    # even lanes from min, odd from max
    # ymm1
    vmovdqa     %ymm1, %ymm2
    vpermq      $0xB1, %ymm2, %ymm2
    vpminsq     %ymm2, %ymm1, %ymm3
    vpmaxsq     %ymm2, %ymm1, %ymm4
    vpblendq    $0xA, %ymm4, %ymm3, %ymm1

    # ------------------------------------------------------------
    # Stage 2: {0,2}, {1,3}, {4,6}, {5,7}  (distance 2)
    # ------------------------------------------------------------
    # ymm0
    vmovdqa     %ymm0, %ymm2
    vpermq      $0x4E, %ymm2, %ymm2          # swap lanes (0<->2, 1<->3)
    vpminsq     %ymm2, %ymm0, %ymm3
    vpmaxsq     %ymm2, %ymm0, %ymm4
    vpblendq    $0xC, %ymm4, %ymm3, %ymm0    # lanes 0,1 from min; 2,3 from max
    # ymm1
    vmovdqa     %ymm1, %ymm2
    vpermq      $0x4E, %ymm2, %ymm2
    vpminsq     %ymm2, %ymm1, %ymm3
    vpmaxsq     %ymm2, %ymm1, %ymm4
    vpblendq    $0xC, %ymm4, %ymm3, %ymm1

    # ------------------------------------------------------------
    # Stage 3: {1,2}, {5,6}  (middle adjacent)
    # ------------------------------------------------------------
    # ymm0
    vmovdqa     %ymm0, %ymm2
    vpermq      $0xD8, %ymm2, %ymm2          # swap lanes 1<->2
    vpminsq     %ymm2, %ymm0, %ymm3
    vpmaxsq     %ymm2, %ymm0, %ymm4
    vpblendq    $0xC, %ymm4, %ymm3, %ymm0    # lanes 0,1 from min; 2,3 from max
    # ymm1
    vmovdqa     %ymm1, %ymm2
    vpermq      $0xD8, %ymm2, %ymm2
    vpminsq     %ymm2, %ymm1, %ymm3
    vpmaxsq     %ymm2, %ymm1, %ymm4
    vpblendq    $0xC, %ymm4, %ymm3, %ymm1

    # ------------------------------------------------------------
    # Cross-register comparators (indices 0..3 in ymm0, 4..7 in ymm1)
    # Extract 128-bit halves to XMM registers for pairwise work.
    #   xmm2 = ymm0[127:0]   (indices 0,1)
    #   xmm3 = ymm0[255:128] (indices 2,3)
    #   xmm4 = ymm1[127:0]   (indices 4,5)
    #   xmm5 = ymm1[255:128] (indices 6,7)
    # ------------------------------------------------------------
    vextracti128 $0, %ymm0, %xmm2
    vextracti128 $1, %ymm0, %xmm3
    vextracti128 $0, %ymm1, %xmm4
    vextracti128 $1, %ymm1, %xmm5

    # 10: {0,4}  -> xmm2[0] vs xmm4[0]
    vpunpcklqdq %xmm4, %xmm2, %xmm6
    vmovdqa     %xmm6, %xmm7
    vpermilpd   $1, %xmm7, %xmm7
    vpminsq     %xmm7, %xmm6, %xmm6
    vpmaxsq     %xmm7, %xmm6, %xmm7
    vpblendq    $0x1, %xmm6, %xmm2, %xmm2
    vpblendq    $0x1, %xmm7, %xmm4, %xmm4

    # 11: {3,7}  -> xmm3[1] vs xmm5[1]
    vpunpckhqdq %xmm5, %xmm3, %xmm6
    vmovdqa     %xmm6, %xmm7
    vpermilpd   $1, %xmm7, %xmm7
    vpminsq     %xmm7, %xmm6, %xmm6
    vpmaxsq     %xmm7, %xmm6, %xmm7
    vpblendq    $0x2, %xmm6, %xmm3, %xmm3
    vpblendq    $0x2, %xmm7, %xmm5, %xmm5

    # 12: {1,5}  -> xmm2[1] vs xmm4[1]
    vpunpckhqdq %xmm4, %xmm2, %xmm6
    vmovdqa     %xmm6, %xmm7
    vpermilpd   $1, %xmm7, %xmm7
    vpminsq     %xmm7, %xmm6, %xmm6
    vpmaxsq     %xmm7, %xmm6, %xmm7
    vpblendq    $0x2, %xmm6, %xmm2, %xmm2
    vpblendq    $0x2, %xmm7, %xmm4, %xmm4

    # 13: {2,6}  -> xmm3[0] vs xmm5[0]
    vpunpcklqdq %xmm5, %xmm3, %xmm6
    vmovdqa     %xmm6, %xmm7
    vpermilpd   $1, %xmm7, %xmm7
    vpminsq     %xmm7, %xmm6, %xmm6
    vpmaxsq     %xmm7, %xmm6, %xmm7
    vpblendq    $0x1, %xmm6, %xmm3, %xmm3
    vpblendq    $0x1, %xmm7, %xmm5, %xmm5

    # 14: {1,4}  -> xmm2[1] vs xmm4[0]
    vpermilpd   $1, %xmm2, %xmm6          # [1,0]
    vpunpcklqdq %xmm4, %xmm6, %xmm6       # [1,4]
    vmovdqa     %xmm6, %xmm7
    vpermilpd   $1, %xmm7, %xmm7
    vpminsq     %xmm7, %xmm6, %xmm6
    vpmaxsq     %xmm7, %xmm6, %xmm7
    vpblendq    $0x2, %xmm6, %xmm2, %xmm2 # min -> xmm2[1]
    vpblendq    $0x1, %xmm7, %xmm4, %xmm4 # max -> xmm4[0]

    # 15: {3,6}  -> xmm3[1] vs xmm5[0]
    vpermilpd   $1, %xmm3, %xmm6          # [3,2]
    vpunpcklqdq %xmm5, %xmm6, %xmm6       # [3,6]
    vmovdqa     %xmm6, %xmm7
    vpermilpd   $1, %xmm7, %xmm7
    vpminsq     %xmm7, %xmm6, %xmm6
    vpmaxsq     %xmm7, %xmm6, %xmm7
    vpblendq    $0x2, %xmm6, %xmm3, %xmm3 # min -> xmm3[1]
    vpblendq    $0x1, %xmm7, %xmm5, %xmm5 # max -> xmm5[0]

    # 16: {2,4}  -> xmm3[0] vs xmm4[0]
    vpunpcklqdq %xmm4, %xmm3, %xmm6       # [2,4]
    vmovdqa     %xmm6, %xmm7
    vpermilpd   $1, %xmm7, %xmm7
    vpminsq     %xmm7, %xmm6, %xmm6
    vpmaxsq     %xmm7, %xmm6, %xmm7
    vpblendq    $0x1, %xmm6, %xmm3, %xmm3 # min -> xmm3[0]
    vpblendq    $0x1, %xmm7, %xmm4, %xmm4 # max -> xmm4[0]

    # 17: {3,5}  -> xmm3[1] vs xmm4[1]
    vpunpckhqdq %xmm4, %xmm3, %xmm6       # [3,5]
    vmovdqa     %xmm6, %xmm7
    vpermilpd   $1, %xmm7, %xmm7
    vpminsq     %xmm7, %xmm6, %xmm6
    vpmaxsq     %xmm7, %xmm6, %xmm7
    vpblendq    $0x2, %xmm6, %xmm3, %xmm3 # min -> xmm3[1]
    vpblendq    $0x2, %xmm7, %xmm4, %xmm4 # max -> xmm4[1]

    # 18: {3,4}  -> xmm3[1] vs xmm4[0]
    vpermilpd   $1, %xmm3, %xmm6          # [3,2]
    vpunpcklqdq %xmm4, %xmm6, %xmm6       # [3,4]
    vmovdqa     %xmm6, %xmm7
    vpermilpd   $1, %xmm7, %xmm7
    vpminsq     %xmm7, %xmm6, %xmm6
    vpmaxsq     %xmm7, %xmm6, %xmm7
    vpblendq    $0x2, %xmm6, %xmm3, %xmm3 # min -> xmm3[1]
    vpblendq    $0x1, %xmm7, %xmm4, %xmm4 # max -> xmm4[0]

    # ------------------------------------------------------------
    # Merge updated 128-bit halves back into YMM registers
    # ------------------------------------------------------------
    vinserti128 $0, %xmm2, %ymm0, %ymm0
    vinserti128 $1, %xmm3, %ymm0, %ymm0
    vinserti128 $0, %xmm4, %ymm1, %ymm1
    vinserti128 $1, %xmm5, %ymm1, %ymm1

    # Store sorted chunk
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    # Next chunk
    add     $64, %rsi
    dec     %rcx
    jnz     .Lchunk_loop

.Lexit:
    ret

.size sort8, .-sort8
