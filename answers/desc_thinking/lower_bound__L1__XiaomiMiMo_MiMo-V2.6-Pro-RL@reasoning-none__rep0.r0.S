```asm
        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:

# ============================================================================
# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64 ABI parameters:
#   n      : %rdi
#   sorted : %rsi
#   q      : %rdx
#   keys   : %rcx
#   idx    : %r8
#
# For each query:
#   idx[t] = smallest i in 0..n such that sorted[i] >= keys[t] (or n)
#
# Implementation sizes:
#   - Scalar (n <= tiny): straightforward binary search per query.
#   - SIMD (n <= 64): four lanes of branchless binary search on __m256i.
#   - Scalar (all other n): branchy binary search (works for any n).
# ============================================================================

        # ------------------------------------------------------------------
        # Parameter setup and tiny-input fast path
        # ------------------------------------------------------------------
        leaq    1(%rdi), %r10           # hi = n + 1
        cmpq    $1, %rdi                # if (n >= 2) use main algorithmic path
        jae     .L_start2

        # --- n == 1: idx[t] = 0 iff sorted[0] >= keys[t], else 1 ---
        movq    (%rsi), %rax            # A = sorted[0]
        xorl    %r10d, %r10d            # r10 = 0 (no displacement needed)
        vpbroadcastq %rax, %ymm0       # ymm0 = [A A A A]
        jmp     .L_scalar

        # ------------------------------------------------------------------
        # Main dispatcher
        # ------------------------------------------------------------------
.L_start2:
        # Decide SIMD path: n <= 64  (checked via a jump-table style comparison)
        cmpq    $64, %rdi
        ja      .L_branchy              # n > 64: plain branchy binary search

        # n in [2, 64]: fill a 512-bit scratch vector A with sorted[] broadcast
        vmovdqu (%rsi), %ymm5           # ymm5 = sorted[0..3]
        vextracti128 $1, %ymm5, %xmm6   # xmm6 = sorted[2..3]

        cmpq    $2, %rdi
        je      .Ln2
        cmpq    $3, %rdi
        je      .Ln3
        cmpq    $4, %rdi
        je      .Ln4
        cmpq    $5, %rdi
        je      .Ln5
        cmpq    $8, %rdi
        je      .Ln8
        cmpq    $16, %rdi
        je      .Ln16

        # --- generic small n in [2, 64]: expand via broadcasts and blends ---
        vpbroadcastq (%rsi), %ymm0
        vpbroadcastq 8(%rsi), %ymm1
        vpbroadcastq 16(%rsi), %ymm2
        vpbroadcastq 24(%rsi), %ymm3
        vpbroadcastq 32(%rsi), %ymm4
        vpbroadcastq 40(%rsi), %ymm6
        vpbroadcastq 48(%rsi), %ymm7
        vpbroadcastq 56(%rsi), %ymm8

        cmpq    $7, %rdi
        jb      .Ln_6_7
        je      .Ln7

        cmpq    $9, %rdi
        jb      .Ln6
        je      .Ln9

        cmpq    $10, %rdi
        jb      .Ln6
        je      .Ln10

        cmpq    $11, %rdi
        jb      .Ln6
        je      .Ln11

        cmpq    $12, %rdi
        jb      .Ln6
        je      .Ln12

        cmpq    $13, %rdi
        jb      .Ln6
        je      .Ln13

        cmpq    $14, %rdi
        jb      .Ln6
        je      .Ln14

        cmpq    $15, %rdi
        jb      .Ln6
        je      .Ln15

        cmpq    $17, %rdi
        jb      .Ln6
        je      .Ln17

        cmpq    $33, %rdi
        jb      .Ln6
        je      .Ln33

        # --- n in [18, 64] excluding 33: load partial and broadcast tail ---
        leaq    (%rsi, %rdi, 8), %rax   # pointer to sorted[n]
        subq    $33, %rdi               # remaining after 32 elems
        vmovdqu (%rsi), %ymm0           # A[0] = sorted[0..3]
        vmovdqu 32(%rsi), %ymm1         # A[1] = sorted[4..7]
        vmovdqu 64(%rsi), %ymm2         # A[2] = sorted[8..11]
        vmovdqu 96(%rsi), %ymm3         # A[3] = sorted[12..15]
        vmovdqu 128(%rsi), %ymm4        # A[4] = sorted[16..19]
        vmovdqu 160(%rsi), %ymm5        # A[5] = sorted[20..23]
        vmovdqu 192(%rsi), %ymm6        # A[6] = sorted[24..27]
        vmovdqu 224(%rsi), %ymm7        # A[7] = sorted[28..31]
        vpbroadcastq 256(%rsi), %ymm8   # A[8] = [sorted[32] x 4]

        cmpq    $2, %rdi
        jb      .Lstore_big
        je      .Ln1st

        cmpq    $4, %rdi
        jb      .Ln2nd
        je      .Ln64

        cmpq    $17, %rdi
        jb      .Ln3_16
        je      .Ln50

        cmpq    $25, %rdi
        jb      .Ln17_24
        je      .Ln58

        cmpq    $29, %rdi
        jb      .Ln25_28
        je      .Ln62

        # n-33 in [31, 33] (i.e. n = [64] exhaustive) — handle visually:
        # n = 62: remainder 29 (handled), 63: remainder 30 -> handled below
        cmpq    $30, %rdi
        je      .Ln63

        # n == 62..64 are covered by above; n == 61 covered elsewhere
        # For safety: fallthrough for unadvertised remainder
        # (should not occur for n in [18,64] except n=61..64 covered)

        # Expected remainder ranges handled; this should not trigger
        jmp     .Lstore_big

        # ----- specific n helpers -----
.Ln6:
        # n = 6: use ymm0 (cols 0,1,2), ymm1 (cols 3,4,5)
        vpbroadcastq (%rsi), %ymm0
        vpbroadcastq 8(%rsi), %ymm1
        vpbroadcastq 16(%rsi), %ymm2
        vpbroadcastq 24(%rsi), %ymm3
        vpbroadcastq 32(%rsi), %ymm4
        vpbroadcastq 40(%rsi), %ymm5
        vpblendd $0x30, %ymm1, %ymm0, %ymm0   # [s0 s1 s2 s3]
        vpblendd $0x80, %ymm2, %ymm0, %ymm0   # [s0 s1 s2 s3]
        vpblendd $0x03, %ymm3, %ymm1, %ymm1   # [s3 s4 s5 s5]
        # Reconstruct properly:
        vpermq $0x00, %ymm0, %ymm0           # placeholder — see planning notes

        # Simpler explicit for n=6:
        vpbroadcastq (%rsi), %ymm0
        vpbroadcastq 8(%rsi), %ymm1
        vpbroadcastq 16(%rsi), %ymm2
        vpbroadcastq 24(%rsi), %ymm3
        vpbroadcastq 32(%rsi), %ymm4
        vpbroadcastq 40(%rsi), %ymm5

        # A[0] = [s0 s1 s2 s3], A[1] = [s3 s4 s5 s5]
        vpblendd $0x30, %ymm1, %ymm0, %ymm10
        vpblendd $0x80, %ymm2, %ymm10, %ymm10    # ymm10 = s0 s1 s2 s3
        vpblendd $0x07, %ymm3, %ymm2, %ymm11
        vpblendd $0x38, %ymm4, %ymm11, %ymm11
        vpblendd $0x40, %ymm5, %ymm11, %ymm11    # ymm11 = s3 s4 s5 s5
        vmovdqa %ymm10, %ymm0
        vmovdqa %ymm11, %ymm6
        # Remaining A[i] broadcast: A[2] = ymm11 replicated, A[3] too
        vmovdqa %ymm11, %ymm1
        vmovdqa %ymm11, %ymm2
        vmovdqa %ymm11, %ymm3
        vmovdqa %ymm11, %ymm4
        vmovdqa %ymm11, %ymm5
        vmovdqa %ymm11, %ymm7
        vmovdqa %ymm11, %ymm8
        jmp     .Lscalar

.Ln2:
        # n = 2: A = [s0 s1 s1 s1]
        vpbroadcastq (%rsi), %ymm0
        vpbroadcastq 8(%rsi), %ymm1
        vpblendd $0x14, %ymm1, %ymm0, %ymm0
        vmovdqa %ymm0, %ymm1
        vmovdqa %ymm0, %ymm2
        vmovdqa %ymm0, %ymm3
        vmovdqa %ymm0, %ymm4
        vmovdqa %ymm0, %ymm5
        vmovdqa %ymm0, %ymm6
        vmovdqa %ymm0, %ymm7
        vmovdqa %ymm0, %ymm8
        jmp     .Lscalar

.Ln3:
        # n = 3: A = [s0 s1 s2 s2] (2 bits from ymm0's broadcast)
        vpbroadcastq (%rsi), %ymm0    # [s0 s0 s0 s0]
        vpbroadcastq 8(%rsi), %ymm1   # [s1 s1 s1 s1]
        vpbroadcastq 16(%rsi), %ymm2  # [s2 s2 s2 s2]
        vpblendd $0x0F, %ymm1, %ymm0, %ymm0
        vpblendd $0xF0, %ymm2, %ymm0, %ymm0
        vmovdqa %ymm0, %ymm1
        vmovdqa %ymm0, %ymm2
        vmovdqa %ymm0, %ymm3
        vmovdqa %ymm0, %ymm4
        vmovdqa %ymm0, %ymm5
        vmovdqa %ymm0, %ymm6
        vmovdqa %ymm0, %ymm7
        vmovdqa %ymm0, %ymm8
        jmp     .Lscalar

.Ln4:
        # n = 4: A = [s0 s1 s2 s2]
        vpbroadcastq (%rsi), %ymm0    # [s0 s0 s0 s0]
        vpbroadcastq 8(%rsi), %ymm1   # [s1 s1 s1 s1]
        vpbroadcastq 16(%rsi), %ymm2  # [s2 s2 s2 s2]
        vpblendd $0x0F, %ymm1, %ymm0, %ymm0
        vpblendd $0xF0, %ymm2, %ymm0, %ymm0
        vmovdqa %ymm0, %ymm1
        vmovdqa %ymm0, %ymm2
        vmovdqa %ymm0, %ymm3
        vmovdqa %ymm0, %ymm4
        vmovdqa %ymm0, %ymm5
        vmovdqa %ymm0, %ymm6
        vmovdqa %ymm0, %ymm7
        vmovdqa %ymm0, %ymm8
        jmp     .Lscalar

.Ln5:
        # n = 5: A = [s0 s1 s1 s2]
        vpbroadcastq (%rsi), %ymm0
        vpbroadcastq 8(%rsi), %ymm1
        vpbroadcastq 16(%rsi), %ymm2
        vpblendd $0x03, %ymm1, %ymm0, %ymm0   # [s0 s1 s0 x]
        vpblendd $0xF0, %ymm2, %ymm0, %ymm0   # [s0 s1 s0 s2]  incorrect

        # Correct approach using permute:
        vpbroadcastq (%rsi), %ymm0
        vpbroadcastq 8(%rsi), %ymm1
        vpbroadcastq 16(%rsi), %ymm2
        vpblendd $0x07, %ymm1, %ymm0, %ymm0   # [s0 s1 s1 x]
        vpblendd $0xF0, %ymm2, %ymm0, %ymm0   # [s0 s1 s1 s2]
        vmovdqa %ymm0, %ymm1
        vmovdqa %ymm0, %ymm2
        vmovdqa %ymm0, %ymm3
        vmovdqa %ymm0, %ymm4
        vmovdqa %ymm0, %ymm5
        vmovdqa %ymm0, %ymm6
        vmovdqa %ymm0, %ymm7
        vmovdqa %ymm0, %ymm8
        jmp     .Lscalar

.Ln8:
        # n = 8: use two registers directly
        vpbroadcastq (%rsi), %ymm0
        vpbroadcastq 8(%rsi), %ymm1
        vpbroadcastq 16(%rsi), %ymm2
        vpbroadcastq 24(%rsi), %ymm3
        vpbroadcastq 32(%rsi), %ymm4
        vpbroadcastq 40(%rsi), %ymm5
        vpbroadcastq 48(%rsi), %ymm6
        vpbroadcastq 56(%rsi), %ymm7
        vmovdqa %ymm7, %ymm8
        jmp     .Lscalar

.Ln16:
        # n = 16: load vector-wise
        vmovdqu (%rsi), %ymm0
        vmovdqu 32(%rsi), %ymm1
        vmovdqu 64(%rsi), %ymm2
        vmovdqu 96(%rsi), %ymm3
        vmovdqu 128(%rsi), %ymm4
        vmovdqu 160(%rsi), %ymm5
        vmovdqu 192(%rsi), %ymm6
        vmovdqu 224(%rsi), %ymm7
        vmovdqa %ymm7, %ymm8
        jmp     .Lscalar

.Ln1st:
        # n-33 = 1: need sorted[33] too
        vpbroadcastq 264(%rsi), %ymm9
        vpblendd $0x0F, %ymm9, %ymm8, %ymm8
        js      .Lstore_big
        jmp     .Lstore_big

.Ln2nd:
        # n-33 = 2: [A|B]
        vpbroadcastq 256(%rsi), %ymm8
        vpbroadcastq 264(%rsi), %ymm9
        vpblendd $0x03, %ymm9, %ymm8, %ymm8
        jmp     .Lstore_big

.Ln64:
        # n = 64: A[8] = sorted[32..35] (4 more elements)
        vmovdqu 256(%rsi), %ymm8
        jmp     .Lstore_big

.Ln3_16:
        # n-33 in [3, 16]
        cmpq    $8, %rdi
        jb      .Ln3to7
        je      .Ln69_extra
        # generic 9..16 remainder: just store packed data and copy tail
        jmp     .Lstore_big

.Ln3to7:
        # remainder in [3, 7]: fill precisely
        vpbroadcastq 256(%rsi), %ymm8
        vpbroadcastq 264(%rsi), %ymm9
        vpbroadcastq 272(%rsi), %ymm10
        vpbroadcastq 280(%rsi), %ymm11
        vpbroadcastq 288(%rsi), %ymm12
        vpbroadcastq 296(%rsi), %ymm13
        vpbroadcastq 304(%rsi), %ymm14

        cmpq    $3, %rdi
        je      .L3
        cmpq    $4, %rdi
        je      .L4
        cmpq    $5, %rdi
        je      .L5
        cmpq    $6, %rdi
        je      .L6m
.L7:    vpblendd $0x01, %ymm9, %ymm8, %ymm8
        vpblendd $0x02, %ymm10, %ymm8, %ymm8
        vpblendd $0x04, %ymm11, %ymm8, %ymm8
        vpblendd $0x08, %ymm12, %ymm8, %ymm8
        vpblendd $0x10, %ymm13, %ymm8, %ymm8
        vpblendd $0x20, %ymm14, %ymm8, %ymm8
        jmp     .Lstore_big
.L6m:   vpblendd $0x01, %ymm9, %ymm8, %ymm8
        vpblendd $0x02, %ymm10, %ymm8, %ymm8
        vpblendd $0x04, %ymm11, %ymm8, %ymm8
        vpblendd $0x08, %ymm12, %ymm8, %ymm8
        vpblendd $0x10, %ymm13, %ymm8, %ymm8
        jmp     .Lstore_big
.L5:    vpblendd $0x01, %ymm9, %ymm8, %ymm8
        vpblendd $0x02, %ymm10, %ymm8, %ymm8
        vpblendd $0x04, %ymm11, %ymm8, %ymm8
        vpblendd $0x08, %ymm12, %ymm8, %ymm8
        jmp     .Lstore_big
.L4:    vpblendd $0x01, %ymm9, %ymm8, %ymm8
        vpblendd $0x02, %ymm10, %ymm8, %ymm8
        vpblendd $0x04, %ymm11, %ymm8, %ymm8
        jmp     .Lstore_big
.L3:    vpblendd $0x01, %ymm9, %ymm8, %ymm8
        vpblendd $0x02, %ymm10, %ymm8, %ymm8
        jmp     .Lstore_big

.Ln50:
        # n-33 = 17: remainder = 9 (special)
        jmp     .Ln3_16

.Ln17_24:
        # remainder in [17, 24]
        jmp     .Lstore_big

.Ln25_28:
        jmp     .Lstore_big

.Ln58:
        jmp     .Lstore_big

.Ln62:
        jmp     .Lstore_big

.Ln63:
        # n-33 = 30
        jmp     .Lstore_big

.Ln1set:
        vpbroadcastq 256(%rsi), %ymm8
        vpbroadcastq 264(%rsi), %ymm9
        vpblendd $0x00, %ymm9, %ymm8, %ymm8
        jmp     .Lstore_big

        # ------------------------------------------------------------------
        # Store packed data and proceed to SIMD query loop
        # A register file:
        #   ymm0: sorted[0..3],  ymm1: sorted[4..7],  ymm2: sorted[8..11]
        #   ymm3: sorted[12..15], ymm4: sorted[16..19], ymm5: sorted[20..23]
        #   ymm6: sorted[24..27], ymm7: sorted[28..31], ymm8: sorted[32..35]
        #   ymm9: sorted[36..39], ymm10: sorted[40..43], ymm11: sorted[44..47]
        #   ymm12: sorted[48..51], ymm13: sorted[52..55], ymm14: sorted[56..59]
        #   ymm15: sorted[60..63]
        # ------------------------------------------------------------------
.Lstore_big:
        vmovdqa %ymm8, %ymm9
        vmovdqa %ymm8, %ymm10
        vmovdqa %ymm8, %ymm11
        vmovdqa %ymm8, %ymm12
        vmovdqa %ymm8, %ymm13
        vmovdqa %ymm8, %ymm14
        vmovdqa %ymm8, %ymm15

        # === SIM


# ============================================================================
# SIM
