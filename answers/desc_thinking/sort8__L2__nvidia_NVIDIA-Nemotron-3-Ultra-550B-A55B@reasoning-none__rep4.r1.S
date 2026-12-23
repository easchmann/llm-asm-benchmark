.text
.globl sort8
.type sort8, @function
sort8:
    .cfi_startproc
    # Arguments: RDI = n, RSI = a
    testq %rdi, %rdi
    jz .Lreturn

    # Number of groups = n / 8
    movq %rdi, %rcx
    shrq $3, %rcx          # %rcx = n / 8
    xorl %eax, %eax        # group index = 0

.Lloop_group:
    # Load 8 elements from a + group*8
    vmovdqu (%rsi,%rax,8), %ymm0

    # ---- Bitonic sort network for 8 elements (4 stages) ----
    # Stage 1: compare-swap adjacent pairs (distance 1)
    vpermq $0xb1, %ymm0, %ymm1          # swap 64-bit lanes within each 128-bit lane: [1,0,3,2]
    vminpd %ymm1, %ymm0, %ymm2          # min(original, swapped)
    vmaxpd %ymm1, %ymm0, %ymm3          # max(original, swapped)
    vblendpd $0x55, %ymm3, %ymm2, %ymm0 # even lanes from min, odd from max -> sorted pairs

    # Stage 2: distance 2
    vpermq $0x4e, %ymm0, %ymm1          # rotate 128-bit lanes by 2: [2,3,0,1]
    vminpd %ymm1, %ymm0, %ymm2
    vmaxpd %ymm1, %ymm0, %ymm3
    vblendpd $0x33, %ymm3, %ymm2, %ymm0 # low 2 from min, high 2 from max -> sorted 4-tuples per lane

    # Stage 3: distance 4 (merge two sorted 4-tuples within each 128-bit lane)
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm1 # swap the two 128-bit lanes
    vminpd %ymm1, %ymm0, %ymm2
    vmaxpd %ymm1, %ymm0, %ymm3
    vblendpd $0x0f, %ymm3, %ymm2, %ymm0 # low 4 from min, high 4 from max -> each 128-bit lane sorted

    # Stage 4: merge the two sorted 128-bit lanes (distance 8 / cross-lane)
    # Create partner: high half of each 128-bit lane goes to low, low goes to high
    vpermq $0x4e, %ymm0, %ymm1          # rotate each 128-bit lane by 2 (64-bit elements)
    vminpd %ymm1, %ymm0, %ymm2
    vmaxpd %ymm1, %ymm0, %ymm3
    vblendpd $0x55, %ymm3, %ymm2, %ymm0 # final sorted order across whole YMM
    # ---------------------------------------------------------

    # Store back
    vmovdqu %ymm0, (%rsi,%rax,8)

    addq $8, %rax
    decq %rcx
    jnz .Lloop_group

.Lreturn:
    vzeroupper
    ret
    .cfi_endproc
.size sort8, .-sort8

