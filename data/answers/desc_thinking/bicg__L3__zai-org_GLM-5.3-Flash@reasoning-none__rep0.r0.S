# ---------------------------------------------------------------------------
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#     s = A^T * r        (m doubles)
#     q = A   * p        (n doubles)
#
# A is n x m, row-major: element (i,j) at A[i*m + j].
# s starts out fully overwritten (zeroed, then accumulated over rows).
# q is written once per row, straight from the dot-product accumulator.
#
# GNU as, AT&T syntax, System V AMD64 ABI.
# Uses only AVX (128/256-bit) instructions: no FMA3, no AVX-512.
# The 7th argument (r) is passed on the stack and lives at [rsp+8] on entry.
# Only call-clobbered registers are used, nothing is pushed, no calls made.
#
# GPR usage
#   rdi = m              constant
#   rsi = n              outer row counter (counts down)
#   rdx = current row of A (advanced by m*8 bytes per row)
#   rcx = r              (advanced by 8 bytes per row)
#   r8  = q              (advanced by 8 bytes per row)
#   r9  = p              constant base
#   r10 = j              element index within a row / scratch
#   r11 = s              base of the accumulating vector
#   rax = scratch
#
# Vector usage
#   ymm0/ymm6 : row chunk            / second row chunk
#   ymm1/ymm7 : p chunk              / second p chunk
#   ymm2/ymm8 : q dot-product accumulators (two independent FP chains)
#   ymm3      : r[i] broadcast
#   ymm4/ymm5 : s chunk / temp product
# ---------------------------------------------------------------------------

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        movq    %rcx, %r11              # r11 = s (persistent base)
        movq    8(%rsp), %rcx           # rcx = r (7th argument, from stack)

# ---- phase 1: zero s (m doubles) ------------------------------------------
        movq    %r11, %rax              # rax = cursor into s
        movq    %rdi, %r10
        shlq    $3, %r10                # r10 = bytes remaining (m * 8)
        vxorpd  %ymm0, %ymm0, %ymm0     # all-zero vector
        .p2align 4
.Lzero_vec:
        cmpq    $32, %r10
        jb      .Lzero_tail
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        subq    $32, %r10
        jmp     .Lzero_vec
.Lzero_tail:
        vxorpd  %xmm1, %xmm1, %xmm1     # zero value for 8-byte stores
.Lzero_s:
        testq   %r10, %r10
        jz      .Lzero_done
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        subq    $8, %r10
        jmp     .Lzero_s
.Lzero_done:

# ---- rax = vector bound of the inner loop: largest multiple of 8 <= m ------
        movq    %rdi, %rax
        andq    $-8, %rax

        testq   %rsi, %rsi              # (defensive) n == 0 -> nothing to do
        jz      .Ldone

# ---- phase 2: for each row i:  q[i] = row . p ;  s += r[i] * row -----------
        .p2align 4
.Louter:                                # rdx = &A[i*m], rcx = &r[i], r8 = &q[i]
        vmovddup    (%rcx), %xmm3           # xmm3 = (r[i], r[i])
        vperm2f128  $0, %ymm3, %ymm3, %ymm3 # ymm3 = (r[i], r[i], r[i], r[i])
        vxorpd      %ymm2, %ymm2, %ymm2     # accA = 0
        vxorpd      %ymm8, %ymm8, %ymm8     # accB = 0
        xorq        %r10, %r10              # j = 0
        cmpq        %rax, %r10
        jae         .Ltail                  # m < 8 -> straight to scalar part

        .p2align 4
.Lvec:                                  # 8 doubles per iteration
        vmovupd (%rdx,%r10,8), %ymm0          # a0 = A[i][j   .. j+3]
        vmovupd 32(%rdx,%r10,8), %ymm6        # a1 = A[i][j+4 .. j+7]
        vmovupd  (%r9,%r10,8), %ymm1          # p0 = p[j   .. j+3]
        vmovupd 32(%r9,%r10,8), %ymm7         # p1 = p[j+4 .. j+7]
        vmulpd   %ymm0, %ymm1, %ymm1
        vaddpd   %ymm1, %ymm2, %ymm2          # accA += a0 * p0
        vmulpd   %ymm6, %ymm7, %ymm7
        vaddpd   %ymm7, %ymm8, %ymm8          # accB += a1 * p1
        vmovupd  (%r11,%r10,8), %ymm4         # s[j .. j+3]
        vmulpd   %ymm0, %ymm3, %ymm5          # a0 * r[i]
        vaddpd   %ymm4, %ymm5, %ymm4
        vmovupd  %ymm4, (%r11,%r10,8)         # s[j .. j+3]   += r[i] * a0
        vmovupd 32(%r11,%r10,8), %ymm4        # s[j+4 .. j+7]
        vmulpd   %ymm6, %ymm3, %ymm5          # a1 * r[i]
        vaddpd   %ymm4, %ymm5, %ymm4
        vmovupd  %ymm4, 32(%r11,%r10,8)       # s[j+4 .. j+7] += r[i] * a1
        addq     $8, %r10
        cmpq     %rax, %r10
        jb       .Lvec

.Ltail:                                 # scalar remainder (up to 7 doubles)
        cmpq    %rdi, %r10
        jae     .Lrow_end
        vmovsd  (%rdx,%r10,8), %xmm0    # a = A[i][j]
        vmulsd  (%r9,%r10,8), %xmm0, %xmm5   # a * p[j]
        vaddsd  %xmm5, %xmm2, %xmm2     # accA += a * p[j]
        vmulsd  %xmm0, %xmm3, %xmm5     # a * r[i]
        vaddsd  (%r11,%r10,8), %xmm5, %xmm5   # s[j] + a*r[i]
        vmovsd  %xmm5, (%r11,%r10,8)    # s[j] = s[j] + a*r[i]
        addq    $1, %r10
        jmp     .Ltail

.Lrow_end:                              # q[i] = horizontal sum of accA + accB
        vaddpd       %ymm8, %ymm2, %ymm2    # merge the two accumulator chains
        vextractf128 $1, %ymm2, %xmm0       # high 128 bits
        vaddpd       %xmm2, %xmm0, %xmm0
        vhaddpd      %xmm0, %xmm0, %xmm0    # full horizontal add in low lane
        vmovsd       %xmm0, (%r8)           # store q[i]
        addq    $8, %r8                     # next q element
        leaq    (%rdx,%rdi,8), %rdx         # next row of A  (+ m*8 bytes)
        addq    $8, %rcx                    # next r element
        decq    %rsi
        jnz     .Louter

.Ldone:
        vzeroupper
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
