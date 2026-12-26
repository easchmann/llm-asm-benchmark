# =============================================================================
# sort8.S
#
#   void sort8(long n, long *a)      (System V AMD64: n -> %rdi, a -> %rsi)
#
# Sorts every group of 8 consecutive 64-bit signed integers a[8g..8g+7]
# into ascending order, in place.  n is a positive multiple of 8.
#
# GNU assembler, AT&T syntax, Linux.  Uses SSE2/AVX/AVX2 only (no AVX-512),
# and performs no calls.
#
# Method (AVX2, 4 groups = 32 longs = 256 bytes per pass, unrolled kernel):
#   * load 4 groups, transpose so that column vector Vi (%ymm i) holds
#     element i of the four groups in lanes 0..3,
#   * run the classic 19 compare-exchange network of the odd-even mergesort
#     for 8 elements, vectorized over the 4 groups (each compare-exchange is
#     one signed 64-bit compare + two blendv min/max per lane):
#        (0,1)(2,3)(4,5)(6,7) | (0,2)(1,3)(4,6)(5,7) | (1,2)(5,6)
#        (0,4)(1,5)(2,6)(3,7) | (2,4)(3,5)           | (1,2)(3,4)(5,6)
#   * transpose back and store.
#
#   A trailing partial chunk (8..24 longs, possible because n % 32 may be
#   nonzero) is routed through a 256-byte stack buffer padded with sorted-
#   again copies; the padded groups are discarded on copy-back.
#
#   NOTE: the main loop must advance %rsi by 32 longs = 256 BYTES per pass.
# =============================================================================
        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 5

# --- compare-exchange macro ---------------------------------------------------
# CE i, j : with the eight column vectors in %ymm0..%ymm7 (Vi = element i of
# the 4 groups in lanes 0..3), arrange so Vi gets min(Vi,Vj) and Vj the max.
# %ymm8 = comparison mask, %ymm9 = min temp.  Signed 64-bit lanes.
        .macro CE i, j
        vpcmpgtq  %ymm\j, %ymm\i, %ymm8         # mask = (Vi > Vj), per lane
        vblendvpd %ymm8, %ymm\j, %ymm\i, %ymm9  # min = mask ? Vj : Vi
        vblendvpd %ymm8, %ymm\i, %ymm\j, %ymm\j # max = mask ? Vi : Vj(old)
        vmovdqa   %ymm9, %ymm\i                 # Vi <- min
        .endm

        .p2align 5
sort8:
        endbr64
        push    %rbx
        sub     $256, %rsp                      # scratch buffer for the tail

# ---- main loop: chunks of 4 groups (32 longs = 256 bytes) at (%rsi) ----------
.Lloop:
        cmp     $32, %rdi
        jb      .Ltail
        lea     .Lretloop(%rip), %r11           # kernel returns to .Lretloop
        jmp     .Lkernel
.Lretloop:
        endbr64
        add     $256, %rsi                      # advance by 32 longs = 256 bytes
        sub     $32, %rdi                       # consumed 32 elements
        jmp     .Lloop

# ---- tail: 8..24 elements, handled via the stack buffer -----------------------
.Ltail:
        test    %rdi, %rdi                      # nothing left (n % 32 == 0)
        jz      .Ldone
        mov     %rsi, %rbx                      # remember tail location
        mov     %rsp, %r10                      # buffer cursor
        mov     %rdi, %rcx
        shr     $2, %rcx                        # 32-byte chunks to copy in
.Lcin:
        vmovups (%rsi), %ymm0
        vmovups %ymm0, (%r10)
        add     $32, %rsi
        add     $32, %r10
        dec     %rcx
        jne     .Lcin
        mov     %rdi, %rdx
        shr     $3, %rdx                        # number of real groups (1..3)
        mov     $4, %rcx
        sub     %rdx, %rcx                      # padding groups = 4 - r
.Lcpad:                                         # pad with copies of last group
        vmovups -64(%r10), %ymm0
        vmovups %ymm0, (%r10)
        vmovups -32(%r10), %ymm1
        vmovups %ymm1, 32(%r10)
        add     $64, %r10
        dec     %rcx
        jne     .Lcpad
        mov     %rsp, %rsi                      # sort the padded buffer
        lea     .Lrettail(%rip), %r11
        jmp     .Lkernel
.Lrettail:
        endbr64
        mov     %rdi, %rcx
        shr     $2, %rcx                        # only the real groups go back
        mov     %rsp, %r10
.Lcout:
        vmovups (%r10), %ymm0
        vmovups %ymm0, (%rbx)
        add     $32, %r10
        add     $32, %rbx
        dec     %rcx
        jne     .Lcout

.Ldone:
        vzeroupper
        add     $256, %rsp
        pop     %rbx
        ret

# ------------------------------------------------------------------------------
# .Lkernel : sort the 4 groups (32 longs = 256 bytes) at (%rsi), in place.
#   entry: %rsi = data, %r11 = return address
#   exit : jmp *%r11   (clobbers %ymm0..%ymm15; preserves all GPRs)
# ------------------------------------------------------------------------------
        .p2align 5
.Lkernel:
        # ---- transpose: memory rows -> 8 column vectors -----------------------
        # group g: elements 0..3 at rsi+64g, elements 4..7 at rsi+64g+32
        vmovups    (%rsi),     %ymm10           # g0.e0..e3
        vmovups    64(%rsi),   %ymm11           # g1.e0..e3
        vmovups    128(%rsi),  %ymm12           # g2.e0..e3
        vmovups    192(%rsi),  %ymm13           # g3.e0..e3
        vpunpcklqdq %ymm11, %ymm10, %ymm8       # [g0p0 g1p0 | g0p2 g1p2]
        vpunpckhqdq %ymm11, %ymm10, %ymm9       # [g0p1 g1p1 | g0p3 g1p3]
        vpunpcklqdq %ymm13, %ymm12, %ymm10      # [g2p0 g3p0 | g2p2 g3p2]
        vpunpckhqdq %ymm13, %ymm12, %ymm11      # [g2p1 g3p1 | g2p3 g3p3]
        vperm2i128 $0x20, %ymm10, %ymm8, %ymm0  # V0 = element 0 of g0..g3
        vperm2i128 $0x31, %ymm10, %ymm8, %ymm2  # V2
        vperm2i128 $0x20, %ymm11, %ymm9, %ymm1  # V1
        vperm2i128 $0x31, %ymm11, %ymm9, %ymm3  # V3
        vmovups    32(%rsi),    %ymm10          # g0.e4..e7
        vmovups    96(%rsi),    %ymm11          # g1.e4..e7
        vmovups    160(%rsi),   %ymm12          # g2.e4..e7
        vmovups    224(%rsi),   %ymm13          # g3.e4..e7
        vpunpcklqdq %ymm11, %ymm10, %ymm8
        vpunpckhqdq %ymm11, %ymm10, %ymm9
        vpunpcklqdq %ymm13, %ymm12, %ymm10
        vpunpckhqdq %ymm13, %ymm12, %ymm11
        vperm2i128 $0x20, %ymm10, %ymm8, %ymm4  # V4 = element 4 of g0..g3
        vperm2i128 $0x31, %ymm10, %ymm8, %ymm6  # V6
        vperm2i128 $0x20, %ymm11, %ymm9, %ymm5  # V5
        vperm2i128 $0x31, %ymm11, %ymm9, %ymm7  # V7

        # ---- 19-comparator sorting network on positions 0..7 ------------------
        # (sort both halves, then Batcher odd-even merge)
        CE 0, 1
        CE 2, 3
        CE 4, 5
        CE 6, 7

        CE 0, 2
        CE 1, 3
        CE 4, 6
        CE 5, 7

        CE 1, 2
        CE 5, 6

        CE 0, 4
        CE 1, 5
        CE 2, 6
        CE 3, 7

        CE 2, 4
        CE 3, 5

        CE 1, 2
        CE 3, 4
        CE 5, 6

        # ---- transpose back and store -----------------------------------------
        vpunpcklqdq %ymm1, %ymm0, %ymm8
        vpunpckhqdq %ymm1, %ymm0, %ymm9
        vpunpcklqdq %ymm3, %ymm2, %ymm10
        vpunpckhqdq %ymm3, %ymm2, %ymm11
        vperm2i128 $0x20, %ymm10, %ymm8, %ymm12 # g0.e0..e3
        vperm2i128 $0x20, %ymm11, %ymm9, %ymm13 # g1.e0..e3
        vmovups %ymm12, (%rsi)
        vperm2i128 $0x31, %ymm10, %ymm8, %ymm12 # g2.e0..e3
        vmovups %ymm13, 64(%rsi)
        vperm2i128 $0x31, %ymm11, %ymm9, %ymm13 # g3.e0..e3
        vmovups %ymm12, 128(%rsi)
        vmovups %ymm13, 192(%rsi)
        vpunpcklqdq %ymm5, %ymm4, %ymm8
        vpunpckhqdq %ymm5, %ymm4, %ymm9
        vpunpcklqdq %ymm7, %ymm6, %ymm10
        vpunpckhqdq %ymm7, %ymm6, %ymm11
        vperm2i128 $0x20, %ymm10, %ymm8, %ymm12 # g0.e4..e7
        vperm2i128 $0x20, %ymm11, %ymm9, %ymm13 # g1.e4..e7
        vmovups %ymm12, 32(%rsi)
        vperm2i128 $0x31, %ymm10, %ymm8, %ymm12 # g2.e4..e7
        vmovups %ymm13, 96(%rsi)
        vperm2i128 $0x31, %ymm11, %ymm9, %ymm13 # g3.e4..e7
        vmovups %ymm12, 160(%rsi)
        vmovups %ymm13, 224(%rsi)
        jmp     *%r11

        .size   sort8, .-sort8
