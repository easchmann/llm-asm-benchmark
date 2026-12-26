# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Vectorized across keys: 4 independent binary searches per ymm register,
# each lane carrying its own (lo, hi).  Active mask = (hi > lo) keeps
# converged lanes frozen and prevents any out-of-bounds access to sorted.
# AVX2 only; no calls; no callee-saved registers used.

    .file   "lower_bound.S"
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    movq    %rdx, %r9
    andq    $-4, %r9                # r9  = q4 = q & ~3  (full groups)
    movq    %rdx, %r10
    andq    $3, %r10                # r10 = rem = q & 3

    vpcmpeqd %ymm7, %ymm7, %ymm7
    vpsrlq  $63, %ymm7, %ymm7       # ymm7 = 1 in every qword lane

    xorl    %eax, %eax              # t = 0 (element index)
    testq   %r9, %r9
    je      .Ltail                  # q < 4: no full groups

# ---------------- full groups of 4 keys --------------------------------
.Lgroup4:
    vmovdqu (%rcx,%rax,8), %ymm2    # keys[t .. t+3]
    vpxor   %xmm0, %xmm0, %xmm0     # ymm0 = lo = 0
    vmovq   %rdi, %xmm1
    vpbroadcastq %xmm1, %ymm1       # ymm1 = hi = n

.Lloop4:
    vpcmpgtq %ymm0, %ymm1, %ymm4    # ymm4 = active mask (hi > lo)
    vmovmskpd %ymm4, %r11d
    testl   %r11d, %r11d
    je      .Ldone4                 # all 4 searches converged

    vpsubq  %ymm0, %ymm1, %ymm3
    vpsrlq  $1, %ymm3, %ymm3
    vpaddq  %ymm0, %ymm3, %ymm3     # ymm3 = mid = lo + (hi - lo)/2 (no overflow)

    vmovdqa %ymm4, %ymm8            # gather mask copy (gather zeroes its mask)
    vpgatherqq %ymm8, (%rsi,%ymm3,8), %ymm5   # ymm5 = sorted[mid], active lanes

    vpcmpgtq %ymm5, %ymm2, %ymm6    # pred = (keys > sorted[mid])
    vpand   %ymm4, %ymm6, %ymm6     # pred &= active
    vpaddq  %ymm7, %ymm3, %ymm8     # ymm8 = mid + 1

# if (sorted[mid] < key) lo = mid+1; else hi = mid;
    vpblendvb %ymm6, %ymm8, %ymm0, %ymm0   # lo = pred ? mid+1 : lo
    vpblendvb %ymm6, %ymm1, %ymm3, %ymm1   # hi = pred ? hi    : mid
    jmp     .Lloop4

.Ldone4:
    vmovdqu %ymm0, (%r8,%rax,8)     # idx[t .. t+3] = lo
    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .Lgroup4

# ---------------- tail: 1-3 keys in one masked group -------------------
# rax == r9 == q4 here (loop exit value, or 0 when q4 == 0)
.Ltail:
    testq   %r10, %r10
    je      .Lret

    leaq    masktab(%rip), %r11
    shlq    $5, %r10                # rem * 32 bytes
    vmovdqa (%r11,%r10), %ymm15     # first rem lanes = all ones

    vmaskmovpd (%rcx,%rax,8), %ymm15, %ymm2 # load only the real key lanes
    vpxor   %xmm0, %xmm0, %xmm0     # dummy lanes search too (idx always valid),
    vmovq   %rdi, %xmm1             # their results are discarded by the store mask
    vpbroadcastq %xmm1, %ymm1

.Lloopt:
    vpcmpgtq %ymm0, %ymm1, %ymm4
    vmovmskpd %ymm4, %r11d
    testl   %r11d, %r11d
    je      .Ldonet

    vpsubq  %ymm0, %ymm1, %ymm3
    vpsrlq  $1, %ymm3, %ymm3
    vpaddq  %ymm0, %ymm3, %ymm3

    vmovdqa %ymm4, %ymm8
    vpgatherqq %ymm8, (%rsi,%ymm3,8), %ymm5

    vpcmpgtq %ymm5, %ymm2, %ymm6
    vpand   %ymm4, %ymm6, %ymm6
    vpaddq  %ymm7, %ymm3, %ymm8

    vpblendvb %ymm6, %ymm8, %ymm0, %ymm0   # lo = pred ? mid+1 : lo
    vpblendvb %ymm6, %ymm1, %ymm3, %ymm1   # hi = pred ? hi    : mid
    jmp     .Lloopt

.Ldonet:
    vmaskmovpd %ymm0, %ymm15, (%r8,%rax,8)  # store only the real idx lanes

.Lret:
    vzeroupper
    ret
    .size   lower_bound, .-lower_bound

    .section .rodata
    .balign 32
masktab:                            # row r: r all-ones qwords, then zeros
    .quad   0,  0,  0,  0
    .quad  -1,  0,  0,  0
    .quad  -1, -1,  0,  0
    .quad  -1, -1, -1,  0

    .section .note.GNU-stack,"",@progbits
