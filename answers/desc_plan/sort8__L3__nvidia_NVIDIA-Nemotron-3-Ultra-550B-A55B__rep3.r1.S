.section .rodata
.align 32
sign_mask:
    .quad 0x8000000000000000, 0x8000000000000000
    .quad 0x8000000000000000, 0x8000000000000000

.section .text
.globl sort8
.type sort8, @function
sort8:
    # Arguments: n in %rdi, a in %rsi
    # n is a positive multiple of 8
    mov     %rdi, %rax          # n
    shr     $3, %rax            # n/8 = number of groups
    test    %rax, %rax
    jz      .Ldone              # if n==0 return (should not happen per spec)
    mov     %rax, %rcx          # loop counter (groups)
    mov     %rsi, %rdi          # %rdi = current group pointer (a)

    vmovdqa sign_mask(%rip), %ymm5   # load sign-flip mask (0x8000... broadcast)

.Lloop:
    # Load 8 elements (64 bytes) into %ymm0 (first 4) and %ymm1 (last 4)
    vmovdqu (%rdi), %ymm0
    vmovdqu 32(%rdi), %ymm1

    # Convert signed to unsigned via XOR with sign mask
    vpxor   %ymm5, %ymm0, %ymm0
    vpxor   %ymm5, %ymm1, %ymm1

    # ============================================================
    # Stage 1: adjacent pairs within each 128-bit lane
    # (0,1), (2,3) in ymm0; (4,5), (6,7) in ymm1
    # ============================================================
    vpermq  $0x11, %ymm0, %ymm2       # swap lanes 0<->1, 2<->3
    vpermq  $0x11, %ymm1, %ymm3
    vpminuq %ymm0, %ymm2, %ymm4
    vpmaxuq %ymm0, %ymm2, %ymm2
    vblendpd $0xA, %ymm2, %ymm4, %ymm0   # even lanes from min, odd from max
    vpminuq %ymm1, %ymm3, %ymm4
    vpmaxuq %ymm1, %ymm3, %ymm3
    vblendpd $0xA, %ymm3, %ymm4, %ymm1

    # ============================================================
    # Stage 2: stride-2 pairs within each YMM (cross 128-bit lanes)
    # (0,2), (1,3) in ymm0; (4,6), (5,7) in ymm1
    # ============================================================
    # ymm0
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2   # ymm2 = [a2,a3, a0,a1]
    vpminuq %ymm0, %ymm2, %ymm3
    vpmaxuq %ymm0, %ymm2, %ymm4
    vblendpd $0xC, %ymm4, %ymm3, %ymm0       # low 128 from min, high 128 from max
    # ymm1
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2
    vpminuq %ymm1, %ymm2, %ymm3
    vpmaxuq %ymm1, %ymm2, %ymm4
    vblendpd $0xC, %ymm4, %ymm3, %ymm1

    # ============================================================
    # Stage 3: (1,2) in ymm0 and (5,6) in ymm1 (cross 128-bit lanes)
    # ============================================================
    # ymm0 lanes 1 and 2
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2
    vpermq $0x11, %ymm2, %ymm2
    vpminuq %ymm0, %ymm2, %ymm3
    vpmaxuq %ymm0, %ymm2, %ymm4
    vblendpd $0x4, %ymm4, %ymm3, %ymm2
    vblendpd $0x6, %ymm2, %ymm0, %ymm0
    # ymm1 lanes 1 and 2
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2
    vpermq $0x11, %ymm2, %ymm2
    vpminuq %ymm1, %ymm2, %ymm3
    vpmaxuq %ymm1, %ymm2, %ymm4
    vblendpd $0x4, %ymm4, %ymm3, %ymm2
    vblendpd $0x6, %ymm2, %ymm1, %ymm1

    # ============================================================
    # Stage 4: lane-wise between ymm0 and ymm1
    # (0,4), (1,5), (2,6), (3,7)
    # ============================================================
    vpminuq %ymm0, %ymm1, %ymm2
    vpmaxuq %ymm0, %ymm1, %ymm3
    vmovdqa %ymm2, %ymm0
    vmovdqa %ymm3, %ymm1

    # ============================================================
    # Stage 5: (2,4) and (3,5)  (cross YMM and cross 128-bit)
    # ============================================================
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2   # ymm2 = ymm1 swapped halves
    vpminuq %ymm0, %ymm2, %ymm3
    vpmaxuq %ymm0, %ymm2, %ymm4
    vblendpd $0xC, %ymm3, %ymm0, %ymm0      # update ymm0 lanes 2,3 with min
    vperm2i128 $0x01, %ymm4, %ymm4, %ymm2   # bring max from lanes 2,3 to 0,1
    vblendpd $0x3, %ymm2, %ymm1, %ymm1      # update ymm1 lanes 0,1 with max

    # ============================================================
    # Stage 6: (1,2), (3,4), (5,6)
    # ============================================================
    # (1,2) in ymm0
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2
    vpermq $0x11, %ymm2, %ymm2
    vpminuq %ymm0, %ymm2, %ymm3
    vpmaxuq %ymm0, %ymm2, %ymm4
    vblendpd $0x4, %ymm4, %ymm3, %ymm2
    vblendpd $0x6, %ymm2, %ymm0, %ymm0
    # (3,4) cross: ymm0[3] vs ymm1[0]
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2   # ymm2 = ymm1 swapped
    vpermq $0x11, %ymm2, %ymm2               # ymm2 lane3 = ymm1 lane0
    vpminuq %ymm0, %ymm2, %ymm3
    vpmaxuq %ymm0, %ymm2, %ymm4
    vblendpd $0x8, %ymm3, %ymm0, %ymm0       # update ymm0 lane3 with min
    # move max from ymm4 lane3 to ymm1 lane0
    vperm2i128 $0x01, %ymm4, %ymm4, %ymm2   # ymm2 lane1 = ymm4 lane3
    vpermq $0x11, %ymm2, %ymm2               # ymm2 lane0 = ymm4 lane3
    vblendpd $0x1, %ymm2, %ymm1, %ymm1       # update ymm1 lane0 with max
    # (5,6) in ymm1
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2
    vpermq $0x11, %ymm2, %ymm2
    vpminuq %ymm1, %ymm2, %ymm3
    vpmaxuq %ymm1, %ymm2, %ymm4
    vblendpd $0x4, %ymm4, %ymm3, %ymm2
    vblendpd $0x6, %ymm2, %ymm1, %ymm1

    # ============================================================
    # Stage 7: (2,3) in ymm0 (high 128) and (4,5) in ymm1 (low 128)
    # ============================================================
    # ymm0 lanes 2,3
    vpermq $0x11, %ymm0, %ymm2
    vpminuq %ymm0, %ymm2, %ymm3
    vpmaxuq %ymm0, %ymm2, %ymm4
    vblendpd $0xA, %ymm4, %ymm3, %ymm2
    vblendpd $0xC, %ymm2, %ymm0, %ymm0
    # ymm1 lanes 0,1
    vpermq $0x11, %ymm1, %ymm2
    vpminuq %ymm1, %ymm2, %ymm3
    vpmaxuq %ymm1, %ymm2, %ymm4
    vblendpd $0xA, %ymm4, %ymm3, %ymm2
    vblendpd $0x3, %ymm2, %ymm1, %ymm1

    # ============================================================
    # Stage 8: (3,4)  ymm0[3] vs ymm1[0]
    # ============================================================
    vextracti128 $1, %ymm0, %xmm2   # high 128 of ymm0 (lanes 2,3)
    vextracti128 $0, %ymm1, %xmm3   # low 128 of ymm1 (lanes 0,1)
    vpextrq $1, %xmm2, %rax         # rax = ymm0 lane3
    vpextrq $0, %xmm3, %rdx         # rdx = ymm1 lane0
    cmp     %rdx, %rax
    jle     .Lno_swap
    xchg    %rax, %rdx
.Lno_swap:
    vpinsrq $1, %rax, %xmm2, %xmm2
    vpinsrq $0, %rdx, %xmm3, %xmm3
    vinserti128 $1, %xmm2, %ymm0, %ymm0
    vinserti128 $0, %xmm3, %ymm1, %ymm1

    # Convert back to signed
    vpxor   %ymm5, %ymm0, %ymm0
    vpxor   %ymm5, %ymm1, %ymm1

    # Store results
    vmovdqu %ymm0, (%rdi)
    vmovdqu %ymm1, 32(%rdi)

    add     $64, %rdi
    dec     %rcx
    jnz     .Lloop

.Ldone:
    ret

.size sort8, .-sort8
