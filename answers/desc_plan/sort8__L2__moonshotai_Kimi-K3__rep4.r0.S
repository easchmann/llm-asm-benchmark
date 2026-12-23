# ---------------------------------------------------------------------------
# void sort8(long n, long *a)
#
#   rdi = n   (positive multiple of 8)
#   rsi = a   (array of n signed 64-bit longs, sorted in place in groups of 8)
#
# Each group (a[8g] .. a[8g+7]) is sorted ascending with a fixed 19-comparator
# Batcher odd-even mergesort network (branchless).
#
#   * AVX2 main loop sorts 4 groups (32 longs, 256 bytes) per iteration:
#     load, 4x4 qword transpose, network on whole YMM registers (one element
#     index per register, one lane per group), transpose back, store.
#   * Scalar tail loop handles the remaining 0..3 groups with GPRs + cmov.
#
# Leaf function, no calls.  Only rbx/rbp of the callee-saved set are used.
# ---------------------------------------------------------------------------

    .text
    .globl  sort8
    .type   sort8, @function

# ---- 4x4 qword transpose of the rows held in \r0,\r1,\r2,\r3 (self-inverse)
#      result written back into the same registers; clobbers ymm8..ymm11
.macro TR4 r0, r1, r2, r3
    vpunpcklqdq %\r1, %\r0, %ymm8         # [r0[0] r1[0] r0[2] r1[2]]
    vpunpckhqdq %\r1, %\r0, %ymm9         # [r0[1] r1[1] r0[3] r1[3]]
    vpunpcklqdq %\r3, %\r2, %ymm10        # [r2[0] r3[0] r2[2] r3[2]]
    vpunpckhqdq %\r3, %\r2, %ymm11        # [r2[1] r3[1] r2[3] r3[3]]
    vperm2i128  $0x20, %ymm10, %ymm8, %\r0
    vperm2i128  $0x20, %ymm11, %ymm9, %\r1
    vperm2i128  $0x31, %ymm10, %ymm8, %\r2
    vperm2i128  $0x31, %ymm11, %ymm9, %\r3
.endm

# ---- signed 64-bit compare-exchange (AVX2): \ra = min(\ra,\rb), \rb = max
.macro VCEX ra, rb
    vmovdqa   %\ra, %ymm13                # save old ra
    vpcmpgtq  %\rb, %\ra, %ymm12          # mask = (ra > rb), all-ones qword
    vpblendvb %ymm12, %\rb, %\ra, %\ra    # ra = mask ? rb     : ra  = min
    vpblendvb %ymm12, %ymm13, %\rb, %\rb  # rb = mask ? old ra : rb  = max
.endm

# ---- signed compare-exchange (scalar): \ra = min(\ra,\rb), \rb = max
.macro SCEX ra, rb
    mov    %\ra, %rbp
    cmp    %\rb, %\ra                     # flags = ra - rb (signed)
    cmovg  %\rb, %\ra                     # if ra > rb: ra = rb  (min)
    cmovg  %rbp, %\rb                     # if ra > rb: rb = old ra (max)
.endm

sort8:
    push   %rbx
    push   %rbp

    mov    %rsi, %rax                     # rax = walking pointer into a
    mov    %rdi, %r10
    shr    $5, %r10                       # r10 = n/32  (# 4-group blocks)
    mov    %rdi, %r9
    shr    $3, %r9
    and    $3, %r9                        # r9  = (n/8) & 3 (0..3 leftover groups)

    test   %r10, %r10
    jz     .Ltail_check

    .p2align 4
.Lvec_loop:
    # ---- load 4 groups of 8 longs (256 bytes total)
    vmovdqu  0(%rax),   %ymm0             # group0: e0..e3
    vmovdqu  64(%rax),  %ymm1             # group1: e0..e3
    vmovdqu  128(%rax), %ymm2             # group2: e0..e3
    vmovdqu  192(%rax), %ymm3             # group3: e0..e3
    vmovdqu  32(%rax),  %ymm4             # group0: e4..e7
    vmovdqu  96(%rax),  %ymm5             # group1: e4..e7
    vmovdqu  160(%rax), %ymm6             # group2: e4..e7
    vmovdqu  224(%rax), %ymm7             # group3: e4..e7

    # ---- transpose: ymmX now holds element X of all 4 groups (one lane/group)
    TR4 ymm0, ymm1, ymm2, ymm3            # E0 E1 E2 E3
    TR4 ymm4, ymm5, ymm6, ymm7            # E4 E5 E6 E7

    # ---- Batcher odd-even mergesort network (19 compare-exchanges)
    VCEX ymm0, ymm1                       # S1
    VCEX ymm2, ymm3
    VCEX ymm4, ymm5
    VCEX ymm6, ymm7
    VCEX ymm0, ymm2                       # S2
    VCEX ymm1, ymm3
    VCEX ymm4, ymm6
    VCEX ymm5, ymm7
    VCEX ymm1, ymm2                       # S3
    VCEX ymm5, ymm6
    VCEX ymm0, ymm4                       # S4
    VCEX ymm1, ymm5
    VCEX ymm2, ymm6
    VCEX ymm3, ymm7
    VCEX ymm2, ymm4                       # S5
    VCEX ymm3, ymm5
    VCEX ymm1, ymm2                       # S6
    VCEX ymm3, ymm4
    VCEX ymm5, ymm6

    # ---- transpose back to row (group) layout
    TR4 ymm0, ymm1, ymm2, ymm3
    TR4 ymm4, ymm5, ymm6, ymm7

    # ---- store 4 sorted groups
    vmovdqu  %ymm0, 0(%rax)
    vmovdqu  %ymm4, 32(%rax)
    vmovdqu  %ymm1, 64(%rax)
    vmovdqu  %ymm5, 96(%rax)
    vmovdqu  %ymm2, 128(%rax)
    vmovdqu  %ymm6, 160(%rax)
    vmovdqu  %ymm3, 192(%rax)
    vmovdqu  %ymm7, 224(%rax)

    add    $256, %rax
    dec    %r10
    jnz    .Lvec_loop

.Ltail_check:
    test   %r9, %r9
    jz     .Ldone

    .p2align 4
.Lscalar_loop:
    # ---- load one group of 8 longs
    mov    0(%rax),  %rcx                 # e0
    mov    8(%rax),  %rdx                 # e1
    mov    16(%rax), %rsi                 # e2
    mov    24(%rax), %rdi                 # e3
    mov    32(%rax), %r8                  # e4
    mov    40(%rax), %r10                 # e5
    mov    48(%rax), %r11                 # e6
    mov    56(%rax), %rbx                 # e7

    # ---- same 19-comparator network, cmov based
    SCEX   rcx, rdx                       # (0,1) S1
    SCEX   rsi, rdi                       # (2,3)
    SCEX   r8,  r10                       # (4,5)
    SCEX   r11, rbx                       # (6,7)
    SCEX   rcx, rsi                       # (0,2) S2
    SCEX   rdx, rdi                       # (1,3)
    SCEX   r8,  r11                       # (4,6)
    SCEX   r10, rbx                       # (5,7)
    SCEX   rdx, rsi                       # (1,2) S3
    SCEX   r10, r11                       # (5,6)
    SCEX   rcx, r8                        # (0,4) S4
    SCEX   rdx, r10                       # (1,5)
    SCEX   rsi, r11                       # (2,6)
    SCEX   rdi, rbx                       # (3,7)
    SCEX   rsi, r8                        # (2,4) S5
    SCEX   rdi, r10                       # (3,5)
    SCEX   rdx, rsi                       # (1,2) S6
    SCEX   rdi, r8                        # (3,4)
    SCEX   r10, r11                       # (5,6)

    # ---- store sorted group
    mov    %rcx, 0(%rax)
    mov    %rdx, 8(%rax)
    mov    %rsi, 16(%rax)
    mov    %rdi, 24(%rax)
    mov    %r8,  32(%rax)
    mov    %r10, 40(%rax)
    mov    %r11, 48(%rax)
    mov    %rbx, 56(%rax)

    add    $64, %rax
    dec    %r9
    jnz    .Lscalar_loop

.Ldone:
    vzeroupper
    pop    %rbp
    pop    %rbx
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
