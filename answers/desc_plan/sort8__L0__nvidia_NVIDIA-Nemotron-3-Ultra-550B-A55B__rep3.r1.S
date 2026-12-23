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
    vpermq      %ymm2, %ymm2, $0xB1          # swap lanes (0<->1, 2<->3)
    vpminsq     %ymm2, %ymm0, %ymm3
    vpmaxsq     %ymm2, %ymm0, %ymm4
    vpblendq    %ymm3, %ymm4, %ymm0, $0xA    # even lanes from min, odd from max
    # ymm1
    vmovdqa     %ymm1, %ymm2
    vpermq      %ymm2, %ymm2, $0xB1
    vpminsq     %ymm2, %ymm1, %ymm3
    vpmaxsq     %ymm2, %ymm1, %ymm4
    vpblendq    %ymm3, %ymm4, %ymm1, $0xA

    # ------------------------------------------------------------
    # Stage 2: {0,2}, {1,3}, {4,6}, {5,7}  (distance 2)
    # ------------------------------------------------------------
    # ymm0
    vmovdqa     %ymm0, %ymm2
    vpermq      %ymm2, %ymm2, $0x4E          # swap lanes (0<->2, 1<->3)
    vpminsq     %ymm2, %ymm0, %ymm3
    vpmaxsq     %ymm2, %ymm0, %ymm4
    vpblendq    %ymm3, %ymm4, %ymm0, $0xC    # lanes 0,1 from min; 2,3 from max
    # ymm1
    vmovdqa     %ymm1, %ymm2
    vpermq      %ymm2, %ymm2, $0x4E
    vpminsq     %ymm2, %ymm1, %ymm3
    vpmaxsq     %ymm2, %ymm1, %ymm4
    vpblendq    %ymm3, %ymm4, %ymm1, $0xC

    # ------------------------------------------------------------
    # Stage 3: {1,2}, {5,6}  (middle adjacent)
    # ------------------------------------------------------------
    # ymm0
    vmovdqa     %ymm0, %ymm2
    vpermq      %ymm2, %ymm2, $0xD8          # swap lanes 1<->2
    vpminsq     %ymm2, %ymm0, %ymm3
    vpmaxsq     %ymm2, %ymm0, %ymm4
    vpblendq    %ymm3, %ymm4, %ymm0, $0x4    # lane1 from min, lane2 from max
    # ymm1
    vmovdqa     %ymm1, %ymm2
    vpermq      %ymm2, %ymm2, $0xD8
    vpminsq     %ymm2, %ymm1, %ymm3
    vpmaxsq     %ymm2, %ymm1, %ymm4
    vpblendq    %ymm3, %ymm4, %ymm1, $0x4

    # ------------------------------------------------------------
    # Cross-register comparators (indices 0..3 in ymm0, 4..7 in ymm1)
    # Extract 128-bit halves to XMM registers for pairwise work.
    #   xmm2 = ymm0[127:0]   (indices 0,1)
    #   xmm3 = ymm0[255:128] (indices 2,3)
    #   xmm4 = ymm1[127:0]   (indices 4,5)
    #   xmm5 = ymm1[255:128] (indices 6,7)
    # ------------------------------------------------------------
    vextracti128 %ymm0, %xmm2, $0
    vextracti128 %ymm0, %xmm3, $1
    vextracti128 %ymm1, %xmm4, $0
    vextracti128 %ymm1, %xmm5, $1

    # 10: {0,4}  -> xmm2[0] vs xmm4[0]
    vpunpcklqdq %xmm2, %xmm4, %xmm6       # xmm6 = [0,4]
    vmovdqa     %xmm6, %xmm7
    vpermilpd   %xmm7, %xmm7, $1          # xmm7 = [4,0]
    vpminsq     %xmm7, %xmm6, %xmm6       # xmm6 = [min, min]
    vpmaxsq     %xmm7, %xmm6, %xmm7       # xmm7 = [max, max]
    vpblendq    %xmm6, %xmm2, %xmm2, $0x2 # lane0 from min, lane1 from original
    vpblendq    %xmm7, %xmm4, %xmm4, $0x2 # lane0 from max, lane1 from original

    # 11: {3,7}  -> xmm3[1] vs xmm5[1]
    vpunpckhqdq %xmm3, %xmm5, %xmm6       # xmm6 = [3,7]
    vmovdqa     %xmm6, %xmm7
    vpermilpd   %xmm7, %xmm7, $1          # xmm7 = [7,3]
    vpminsq     %xmm7, %xmm6, %xmm6       # xmm6 = [min, min]
    vpmaxsq     %xmm7, %xmm6, %xmm7       # xmm7 = [max, max]
    vpblendq    %xmm6, %xmm3, %xmm3, $0x1 # lane0 from original, lane1 from min
    vpblendq    %xmm7, %xmm5, %xmm5, $0x1 # lane0 from original, lane1 from max

    # 12: {1,5}  -> xmm2[1] vs xmm4[1]
    vpunpckhqdq %xmm2, %xmm4, %xmm6       # xmm6 = [1,5]
    vmovdqa     %xmm6, %xmm7
    vpermilpd   %xmm7, %xmm7, $1          # xmm7 = [5,1]
    vpminsq     %xmm7, %xmm6, %xmm6       # xmm6 = [min, min]
    vpmaxsq     %xmm7, %xmm6, %xmm7       # xmm7 = [max, max]
    vpblendq    %xmm6, %xmm2, %xmm2, $0x1 # lane0 from original, lane1 from min
    vpblendq    %xmm7, %xmm4, %xmm4, $0x1 # lane0 from original, lane1 from max

    # 13: {2,6}  -> xmm3[0] vs xmm5[0]
    vpunpcklqdq %xmm3, %xmm5, %xmm6       # xmm6 = [2,6]
    vmovdqa     %xmm6, %xmm7
    vpermilpd   %xmm7, %xmm7, $1          # xmm7 = [6,2]
    vpminsq     %xmm7, %xmm6, %xmm6       # xmm6 = [min, min]
    vpmaxsq     %xmm7, %xmm6, %xmm7       # xmm7 = [max, max]
    vpblendq    %xmm6, %xmm3, %xmm3, $0x2 # lane0 from min, lane1 from original
    vpblendq    %xmm7, %xmm5, %xmm5, $0x2 # lane0 from max, lane1 from original

    # 14: {1,4}  -> xmm2[1] vs xmm4[0]
    # Need to bring xmm2[1] and xmm4[0] together.
    vpermilpd   %xmm2, %xmm6, $1          # xmm6 = [1,0] (swap lanes of xmm2)
    vpunpcklqdq %xmm4, %xmm6, %xmm6       # xmm6 = [1,4] (low of xmm4=4, low of xmm6=1)
    vmovdqa     %xmm6, %xmm7
    vpermilpd   %xmm7, %xmm7, $1          # xmm7 = [4,1]
    vpminsq     %xmm7, %xmm6, %xmm6       # xmm6 = [min, min]
    vpmaxsq     %xmm7, %xmm6, %xmm7       # xmm7 = [max, max]
    # Write back: xmm2[1] = min, xmm4[0] = max
    vpblendq    %xmm6, %xmm2, %xmm2, $0x1 # xmm2: lane0 from original (src2), lane1 from min (src1) -> mask 0x1? Wait: src1=min, src2=original. We want lane0=original (src2), lane1=min (src1). So mask bit0=1 (src2), bit1=0 (src1) => 0x1.
    vpblendq    %xmm7, %xmm4, %xmm4, $0x2 # xmm4: lane0=max (src1), lane1=original (src2) => mask 0x2.

    # 15: {3,6}  -> xmm3[1] vs xmm5[0]
    vpermilpd   %xmm3, %xmm6, $1          # xmm6 = [3,2]
    vpunpcklqdq %xmm5, %xmm6, %xmm6       # xmm6 = [3,6]
    vmovdqa     %xmm6, %xmm7
    vpermilpd   %xmm7, %xmm7, $1          # xmm7 = [6,3]
    vpminsq     %xmm7, %xmm6, %xmm6       # xmm6 = [min, min]
    vpmaxsq     %xmm7, %xmm6, %xmm7       # xmm7 = [max, max]
    # Write back: xmm3[1] = min, xmm5[0] = max
    vpblendq    %xmm6, %xmm3, %xmm3, $0x1 # xmm3: lane0 original, lane1 min -> mask 0x1
    vpblendq    %xmm7, %xmm5, %xmm5, $0x2 # xmm5: lane0 max, lane1 original -> mask 0x2

    # 16: {2,4}  -> xmm3[0] vs xmm4[0]
    vpunpcklqdq %xmm3, %xmm4, %xmm6       # xmm6 = [2,4]
    vmovdqa     %xmm6, %xmm7
    vpermilpd   %xmm7, %xmm7, $1          # xmm7 = [4,2]
    vpminsq     %xmm7, %xmm6, %xmm6       # xmm6 = [min, min]
    vpmaxsq     %xmm7, %xmm6, %xmm7       # xmm7 = [max, max]
    # Write back: xmm3[0] = min, xmm4[0] = max
    vpblendq    %xmm6, %xmm3, %xmm3, $0x2 # xmm3: lane0 min, lane1 original -> mask 0x2
    vpblendq    %xmm7, %xmm4, %xmm4, $0x2 # xmm4: lane0 max, lane1 original -> mask 0x2

    # 17: {3,5}  -> xmm3[1] vs xmm4[1]
    vpunpckhqdq %xmm3, %xmm4, %xmm6       # xmm6 = [3,5]
    vmovdqa     %xmm6, %xmm7
    vpermilpd   %xmm7, %xmm7, $1          # xmm7 = [5,3]
    vpminsq     %xmm7, %xmm6, %xmm6       # xmm6 = [min, min]
    vpmaxsq     %xmm7, %xmm6, %xmm7       # xmm7 = [max, max]
    # Write back: xmm3[1] = min, xmm4[1] = max
    vpblendq    %xmm6, %xmm3, %xmm3, $0x1 # xmm3: lane0 original, lane1 min -> mask 0x1
    vpblendq    %xmm7, %xmm4, %xmm4, $0x1 # xmm4: lane0 original, lane1 max -> mask 0x1

    # 18: {3,4}  -> xmm3[1] vs xmm4[0]
    vpermilpd   %xmm3, %xmm6, $1          # xmm6 = [3,2]
    vpunpcklqdq %xmm4, %xmm6, %xmm6       # xmm6 = [3,4]
    vmovdqa     %xmm6, %xmm7
    vpermilpd   %xmm7, %xmm7, $1          # xmm7 = [4,3]
    vpminsq     %xmm7, %xmm6, %xmm6       # xmm6 = [min, min]
    vpmaxsq     %xmm7, %xmm6, %xmm7       # xmm7 = [max, max]
    # Write back: xmm3[1] = min, xmm4[0] = max
    vpblendq    %xmm6, %xmm3, %xmm3, $0x1 # xmm3: lane0 original, lane1 min -> mask 0x1
    vpblendq    %xmm7, %xmm4, %xmm4, $0x2 # xmm4: lane0 max, lane1 original -> mask 0x2

    # ------------------------------------------------------------
    # Merge updated 128-bit halves back into YMM registers
    # ------------------------------------------------------------
    vinserti128 %xmm2, %ymm0, %ymm0, $0
    vinserti128 %xmm3, %ymm0, %ymm0, $1
    vinserti128 %xmm4, %ymm1, %ymm1, $0
    vinserti128 %xmm5, %ymm1, %ymm1, $1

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
