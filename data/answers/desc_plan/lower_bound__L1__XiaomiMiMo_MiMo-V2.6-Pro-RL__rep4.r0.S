# ---------------------------------------------------------------------------
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
#
# System V AMD64:  rdi=n  rsi=sorted  rdx=q  rcx=keys  r8=idx
#
# For every query key k, writes into idx the smallest i (0..n) with
# (i == n) or (sorted[i] >= k).
#
# The search is the classic branchless "binary search on the length":
#   lo = 0, len = n
#   while (len > 0):
#       half = len >> 1 ; mid = lo + half
#       if (sorted[mid] < k) { lo = mid+1; len = len - half - 1; }
#       else                 { len = half; }
#   answer = lo
#
# Strength reduction used in the code:
#     cond ? (len - half - 1) : half   ==   (len - (cond & 1)) >> 1
#     cond ? (mid + 1)       : lo      ==   lo + (cond & (half + 1))
#
# Four independent searches are run concurrently in one ymm register set
# (4 x int64 lanes), one group of 4 query keys per outer iteration.  All
# remainders (q % 4) are handled with masks, so there is a single code path.
# ---------------------------------------------------------------------------

        .text
        .p2align 4

        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        # ---------------- callee-saved registers ----------------
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # ---------------- arguments ----------------
        movq    %rdi, %r12              # r12 = n                (constant)
        movq    %rsi, %r13              # r13 = sorted           (constant)
        movq    %rcx, %r14              # r14 = keys             (walked +32)
        movq    %r8,  %r15              # r15 = idx              (walked +32)
        movq    %rdx, %rbx              # rbx = remaining keys   (q, -4 each)

        # ---------------- vector constants ----------------
        vpxor    %ymm8,  %ymm8, %ymm8   # ymm8  = 0            (all lanes)
        vpcmpeqq %ymm8,  %ymm8, %ymm9   # ymm9  = -1           (all lanes)
        vpsrlq   $63, %ymm9, %ymm12     # ymm12 = 1            (all lanes)
        vmovq    %r12, %xmm15
        vpbroadcastq %xmm15, %ymm10     # ymm10 = n            (all lanes)

# ---------------------------------------------------------------------------
# Outer loop: one group of up to 4 query keys.
#   rax = min(4, remaining) == number of valid lanes of this group.
# -------------------------------------------------------------------------
.Lgroup:
        movq    %rbx, %rax
        movq    $4, %rdx
        cmpq    %rdx, %rax
        cmova   %rdx, %rax              # rax = min(4, rbx)

        leaq    .Lmasks(%rip), %rdx
        vmovdqu -32(%rdx,%rax,32), %ymm11      # ytail: lanes 0..rax-1 = -1

        # keys of this group, never touching memory past keys[q-1]
        vpmaskmovq (%r14), %ymm11, %ymm0       # ymm0 = keys (garbage in dead lanes)

        vpxor    %ymm1, %ymm1, %ymm1           # ymm1 = lo = 0
        vpand    %ymm11, %ymm10, %ymm2         # ymm2 = len = n (valid lanes), 0 else
        vpcmpeqq %ymm8, %ymm2, %ymm13          # -1 where len == 0
        vpxor    %ymm13, %ymm9, %ymm6          # ymm6 = active = (len != 0)

# ---------------------------------------------------------------------------
# Inner loop: the halving search for all active lanes at once.
# Inv. per lane: 0 <= lo, lo + len <= n, answer is in [lo, lo+len].
#   mid = lo + half < n for every active lane (half <= len-1), so the gather
#   stays inside sorted[0 .. n-1]; inactive lanes are masked out of the gather.
# -------------------------------------------------------------------------
.Lsearch:
        vptest   %ymm6, %ymm6                  # any lane still searching?
        jz       .Lsearch_done

        vpsrlq   $1, %ymm2, %ymm14             # ymm14 = half = len >> 1
        vpaddq   %ymm14, %ymm1, %ymm3          # ymm3  = mid  = lo + half

        vmovdqa  %ymm6, %ymm7                  # gather mask (clobbered by gather)
        vpgatherqq (%r13,%ymm3,8), %ymm7, %ymm4 # ymm4 = sorted[mid]

        vpcmpgtq %ymm4, %ymm0, %ymm5           # cond = (key > sorted[mid])
        vpand    %ymm6, %ymm5, %ymm5           # freeze already finished lanes

        # lo  = cond ? mid+1 : lo  ==  lo + (cond & (half+1))
        vpaddq   %ymm12, %ymm14, %ymm13        # half + 1
        vpand    %ymm5, %ymm13, %ymm13
        vpaddq   %ymm13, %ymm1, %ymm1

        # len = cond ? len-half-1 : half  ==  (len - (cond & 1)) >> 1
        vpand    %ymm5, %ymm12, %ymm15         # cond ? 1 : 0
        vpsubq   %ymm15, %ymm2, %ymm2
        vpsrlq   $1, %ymm2, %ymm2

        # activity: active = (len != 0)
        vpcmpeqq %ymm8, %ymm2, %ymm13          # -1 where len == 0
        vpxor    %ymm13, %ymm9, %ymm6

        jmp      .Lsearch

# ---------------------------------------------------------------------------
.Lsearch_done:
        # idx[t] = lo  (only valid lanes; memory past idx[q-1] is untouched)
        vpmaskmovq %ymm1, %ymm11, (%r15)

        addq     $32, %r14
        addq     $32, %r15
        subq     $4, %rbx
        jg       .Lgroup

        vzeroupper
        popq     %r15
        popq     %r14
        popq     %r13
        popq     %r12
        popq     %rbx
        ret
        .size   lower_bound, .-lower_bound

# ---------------------------------------------------------------------------
# Lane masks, 32 bytes each, entries for 1, 2, 3 and 4 valid lanes.
# (lane 0 occupies the lowest 8 bytes, little-endian qword order)
# -------------------------------------------------------------------------
        .section .rodata
        .p2align 5
.Lmasks:
        .quad   -1,  0,  0,  0          # 1 valid lane
        .quad   -1, -1,  0,  0          # 2 valid lanes
        .quad   -1, -1, -1,  0          # 3 valid lanes
        .quad   -1, -1, -1, -1          # 4 valid lanes

        .section .note.GNU-stack,"",@progbits
