# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# Phase 1: E = A * B   (A: ni x nk, B: nk x nj  -> E: ni x nj)
# Phase 2: F = C * D   (C: nj x nm, D: nm x nl  -> F: nj x nl)
# Phase 3: G = E * F   (E: ni x nj, F: nj x nl  -> G: ni x nl)
#
# One rank-1 accumulation kernel is instantiated three times via a GAS
# macro (macro expansion, not a call).  For each output row: zero the row,
# then for every k broadcast the scalar and do
#   dst_row[:] += scalar(k) * mult_row(k)[:]
# The mult row pointer advances by the row stride on every k-iteration
# (this was the bug in the previous version: it was never advanced).
# Column-wise: 4 doubles per iteration with ymm, remainder (0..3) scalar.

    .text
    .globl  mm3
    .type   mm3, @function

# MKERNEL dstp, multp, scalp, trip, kcnt, vcol
#   dstp  : dst base (register or stack slot holding the pointer)
#   multp : mult base (stack slot holding the pointer)
#   scalp : scalar source base (register or stack slot holding the pointer)
#   trip  : register holding trip count      (read-only)
#   kcnt  : register holding k count         (read-only)
#   vcol  : register holding column count    (read-only)
#
# Register usage inside the kernel:
#   rax : trip counter             (counts down from trip)
#   rsi : current dst row pointer  (cumulative, +8*vcol per trip)
#   rdi : scalar source base pointer
#   r10 : current mult row pointer (reset to mult base each trip,
#                                   +8*vcol bytes per k-iteration)
#   rcx : column byte offset within the current rows
#   rdx : block counter / tail counter scratch
#   r8  : global byte offset into scalar source (advanced 8 per
#         k-iteration, spanning the whole scalar array linearly:
#         trip-major, k-minor)
#   r11 : row stride in bytes = 8 * vcol
#   r15 : k loop counter
#   ymm4: all-zero vector (also used as xmm4 for scalar tail stores)
#   ymm0: broadcast scalar (xmm0 = scalar for the tail)
#   ymm1/ymm2/ymm3: temporaries
#
# Clobbers: rax, rcx, rdx, rsi, rdi, r8, r10, r11, r15 (rbx, r9, r12,
# r13, r14, rbp are preserved by the kernel).

.macro MKERNEL dstp, multp, scalp, trip, kcnt, vcol
    imulq   $8, \vcol, %r11           # row stride (bytes)
    movq    \dstp, %rsi               # dst row pointer (cumulative)
    movq    \scalp, %rdi              # scalar base pointer
    movq    \trip, %rax               # trip counter
    xorl    %r8d, %r8d                # scalar global byte offset
    vxorpd  %ymm4, %ymm4, %ymm4       # zero vector
.Ltrip\@:
    movq    \multp, %r10              # reset mult row pointer to base

    # ---- zero the dst row (vector blocks) ----
    movq    %rsi, %rcx
    movq    \vcol, %rdx
    shrq    $2, %rdx
    jz      .Lzt\@
.Lzv\@:
    vmovupd %ymm4, (%rcx)
    addq    $32, %rcx
    decq    %rdx
    jnz     .Lzv\@
.Lzt\@:
    # ---- zero the dst row (scalar tail, 0..3 elements) ----
    movq    \vcol, %rdx
    andl    $3, %edx
    jz      .Lzd\@
.Lzs\@:
    vmovsd  %xmm4, (%rcx)
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lzs\@
.Lzd\@:
    # ---- k loop: dst_row += scalar(k) * mult_row(k) ----
    movq    \kcnt, %r15
.Lk\@:
    vmovsd  (%rdi,%r8), %xmm0         # scalar value
    vbroadcastsd %xmm0, %ymm0

    xorl    %ecx, %ecx
    movq    \vcol, %rdx
    shrq    $2, %rdx
    jz      .Lvt\@                    # no full 4-double blocks
.Lv\@:
    vmovupd (%r10,%rcx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm2
    vmovupd (%rsi,%rcx), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rcx)
    addq    $32, %rcx
    decq    %rdx
    jnz     .Lv\@
.Lvt\@:
    # ---- scalar tail, 0..3 elements (rcx continues where blocks ended) ----
    movq    \vcol, %rdx
    andl    $3, %edx
    jz      .Lkd\@
.Lst\@:
    vmovsd  (%r10,%rcx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  (%rsi,%rcx), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rcx)
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lst\@
.Lkd\@:
    addq    $8, %r8                   # next scalar (linear over whole array)
    addq    %r11, %r10                # next mult row  <-- the fix
    decq    %r15
    jnz     .Lk\@

    addq    %r11, %rsi                # next dst row
    decq    %rax
    jnz     .Ltrip\@
.endm

mm3:
    pushq   %rbp
    movq    %rsp, %rbp                # stack args at 16(%rbp), 24(%rbp), ...
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8                       # save nm (r8 is clobbered by kernel)

    movq    %rdi, %rbx                # rbx = ni
    movq    %rsi, %r12                # r12 = nj
    movq    %rdx, %r13                # r13 = nk
    movq    %rcx, %r14                # r14 = nl
    # r9 = E (kept for the whole function)

    # ---------------- Phase 1: E = A x B ----------------
    # dst = E (r9), mult = B, scalar source = A
    # trips = ni (rbx), k = nk (r13), columns = nj (r12)
    MKERNEL %r9, 24(%rbp), 16(%rbp), %rbx, %r13, %r12

    # ---------------- Phase 2: F = C x D ----------------
    # dst = F, mult = D, scalar source = C
    # trips = nj (r12), k = nm (saved r8), columns = nl (r14)
    movq    (%rsp), %r13              # r13 = nm
    MKERNEL 32(%rbp), 48(%rbp), 40(%rbp), %r12, %r13, %r14
    addq    $8, %rsp                  # discard the saved-nm slot

    # ---------------- Phase 3: G = E x F ----------------
    # dst = G, mult = F, scalar source = E (r9)
    # trips = ni (rbx), k = nj (r12), columns = nl (r14)
    MKERNEL 56(%rbp), 32(%rbp), %r9, %rbx, %r12, %r14

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, .-mm3
