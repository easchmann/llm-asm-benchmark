/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Vectorized across keys: 4 independent binary searches per ymm register,
 * each lane carrying its own (lo, hi).  The per-lane active mask (hi > lo)
 * keeps converged lanes frozen and, because a gather only touches memory on
 * masked-in lanes, sorted is only ever read at indices 0 .. n-1 (an active
 * lane always satisfies 0 <= lo <= mid < hi <= n, i.e. mid <= n-1).
 *
 * AVX2 only (vmaskmovpd is AVX).  No calls, no stack frame, and no
 * callee-saved registers are touched.
 */

    .file   "lower_bound.S"
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    movq    %rdx, %r9
    andq    $-4, %r9                    /* r9  = q4  = q & ~3  (keys done in full groups) */
    movq    %rdx, %r10
    andq    $3,  %r10                   /* r10 = rem = q & 3   (tail size) */

    vpcmpeqd %ymm7, %ymm7, %ymm7
    vpsrlq  $63, %ymm7, %ymm7           /* ymm7 = constant 1 in every qword lane */

    xorl    %eax, %eax                  /* rax = t, current key index */
    testq   %r9, %r9
    je      .Ltail

/* ---------------- full groups: 4 keys per iteration ---------------- */
.Lgroup4:
    vmovdqu (%rcx,%rax,8), %ymm2        /* ymm2 = keys[t .. t+3] */
    vpxor   %xmm0, %xmm0, %xmm0         /* ymm0 = lo = 0 */
    vmovq   %rdi, %xmm1
    vpbroadcastq %xmm1, %ymm1           /* ymm1 = hi = n */

.Lloop4:
    vpcmpgtq %ymm0, %ymm1, %ymm4        /* ymm4 = active mask: hi > lo, per lane */
    vmovmskpd %ymm4, %r11d
    testl   %r11d, %r11d
    je      .Ldone4                     /* all 4 searches converged */

    vpsubq  %ymm0, %ymm1, %ymm3         /* hi - lo (always non-negative) */
    vpsrlq  $1, %ymm3, %ymm3            /* (hi - lo) >> 1, logical shift */
    vpaddq  %ymm0, %ymm3, %ymm3         /* ymm3 = mid = lo + (hi-lo)/2; lo+hi never formed */

    vmovdqa %ymm4, %ymm8                /* a gather clears its mask, so hand it a copy */
    vpgatherqq %ymm8, (%rsi,%ymm3,8), %ymm5   /* ymm5 = sorted[mid], active lanes only */

    vpcmpgtq %ymm5, %ymm2, %ymm6        /* pred = keys > sorted[mid], i.e. sorted[mid] < key */
    vpand   %ymm4, %ymm6, %ymm6         /* pred &= active: neutralize stale converged lanes */
    vpaddq  %ymm7, %ymm3, %ymm8         /* ymm8 = mid + 1 */

    /* pred ? (lo = mid+1, hi stays) : (hi = mid, lo stays); frozen lanes keep lo == hi */
    vpblendvb %ymm6, %ymm8, %ymm0, %ymm0
    vpblendvb %ymm6, %ymm1, %ymm3, %ymm1
    jmp     .Lloop4

.Ldone4:
    vmovdqu %ymm0, (%r8,%rax,8)         /* idx[t .. t+3] = lo */
    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .Lgroup4

/* -------------- tail: last 1..3 keys in one masked group ------------- */
/* rax == q4 here (the loop exit value, or 0 when q4 == 0). */
.Ltail:
    testq   %r10, %r10
    je      .Lret

    leaq    masktab(%rip), %r11
    shlq    $5, %r10                    /* rem * 32 bytes = table row offset */
    vmovdqa (%r11,%r10), %ymm15         /* first rem lanes all ones, rest zero */

    vmaskmovpd (%rcx,%rax,8), %ymm15, %ymm2   /* fetch only the real key lanes */
    vpxor   %xmm0, %xmm0, %xmm0         /* dummy lanes run a real search too (indexes  */
    vmovq   %rdi, %xmm1                 /* stay in bounds); the masked store discards  */
    vpbroadcastq %xmm1, %ymm1           /* their results                             */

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

    vpblendvb %ymm6, %ymm8, %ymm0, %ymm0
    vpblendvb %ymm6, %ymm1, %ymm3, %ymm1
    jmp     .Lloopt

.Ldonet:
    vmaskmovpd %ymm0, %ymm15, (%r8,%rax,8)    /* write only the real idx lanes */

.Lret:
    vzeroupper
    ret
    .size   lower_bound, .-lower_bound

    .section .rodata
    .balign 32
masktab:                                /* row r: r qwords of -1, then zeros */
    .quad   0,  0,  0,  0
    .quad  -1,  0,  0,  0
    .quad  -1, -1,  0,  0
    .quad  -1, -1, -1,  0

    .section .note.GNU-stack,"",@progbits
