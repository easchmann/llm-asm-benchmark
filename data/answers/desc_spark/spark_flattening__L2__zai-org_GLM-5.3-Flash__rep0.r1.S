/* ---------------------------------------------------------------------------
   void spark_flattening(long n, const double *q, double *flat)

   Computes flattening coefficients for cells 0..n-1.

   All values are scalar doubles processed with SSE2 only.

   Loop logic: f_j is needed for j in [-1, n] (since flat[i] = min of f for
   j = i-1, i, i+1).  f_j is computed once in a sliding-window fashion:
   flat[j-1] = min(f_{j-2}, f_{j-1}, f_j)  for j = 1 .. n
   with f_{j-2}, f_{j-1}, f_j kept in xmm5, xmm6, xmm3.

   Register map (per iteration, r8 = q + 56*(j+1), the base address of cell j):
     r8  + 32 : p_j        r8  + 40 : gamma_j
     r8  - 48 : u_{j-1}    r8  + 64 : u_{j+1}
     r8  - 24 : p_{j-1}    r8  + 88 : p_{j+1}
     r8  - 80 : p_{j-2}    r8 + 144 : p_{j+2}
     xmm0 : dp / b         xmm1 : |p_{j+2}-p_{j-2}| / u_{j+1}
     xmm2 : a              xmm3 : Z-computation / inner / f_j
     xmm4 : dp (saved copy)
     xmm5 : f_{j-2}  xmm6 : f_{j-1}
     xmm8 : |mask|   xmm9 : eta   xmm10 : 1.0  xmm11 : 0.0
     xmm12: 0.85     xmm13: 0.75  xmm14: 10.0  xmm15: 2.0
   --------------------------------------------------------------------------- */

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Leta:   .double 1e-99
.Lone:   .double 1.0
.Lc085:  .double 0.85
.Lc075:  .double 0.75
.Lcten:  .double 10.0
.Lctwo:  .double 2.0

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */

    /* Load constants once. */
    movapd xmm8,  .Labsmask(%rip)      /* absolute-value mask */
    movsd  xmm9,  .Leta(%rip)          /* eta = 1e-99 */
    movsd  xmm10, .Lone(%rip)          /* 1.0 */
    xorpd  xmm11, xmm11                /* 0.0 */
    movsd  xmm12, .Lc085(%rip)         /* 0.85 */
    movsd  xmm13, .Lc075(%rip)         /* 0.75 */
    movsd  xmm14, .Lcten(%rip)         /* 10.0  (1 / (0.85-0.75)) */
    movsd  xmm15, .Lctwo(%rip)         /* 2.0   (1 / (0.75-0.25)) */

    /* r8 points to cell j, starting at j = -1 (byte offset 56*(j+3) = 112). */
    lea    r8, [rsi + 112]
    mov    r10, -1                     /* j */
    movaps xmm5, xmm10                 /* f_{j-2} placeholder, unused until j >= 1 */
    movaps xmm6, xmm10                 /* f_{j-1} placeholder, unused until j >= 1 */

.Lloop:
    /* dp = |p_{j+1} - p_{j-1}| */
    movsd  xmm0, [r8 + 88]             /* p_{j+1} */
    subsd  xmm0, [r8 - 24]             /* - p_{j-1} */
    andpd  xmm0, xmm8                  /* |dp| */
    movsd  xmm4, xmm0                  /* save dp (needed for Z) */

    /* den = max(eta, |p_{j+2} - p_{j-2}|);  b = dp / den */
    movsd  xmm1, [r8 + 144]            /* p_{j+2} */
    subsd  xmm1, [r8 - 80]             /* - p_{j-2} */
    andpd  xmm1, xmm8                  /* |...| */
    maxsd  xmm1, xmm9                  /* max(eta, |...|) */
    divsd  xmm0, xmm1                  /* b = dp / den */

    /* a = max(0, min(1, (0.85 - b) * 10)) */
    movsd  xmm2, xmm12
    subsd  xmm2, xmm0                  /* 0.85 - b */
    mulsd  xmm2, xmm14                 /* * 10 */
    minsd  xmm2, xmm10                 /* min(1, ...) */
    maxsd  xmm2, xmm11                 /* max(0, ...)  -> a */

    /* Z = dp / (gamma_j * p_j);  inner = min(1, (0.75 - Z) * 2) */
    movsd  xmm3, [r8 + 40]             /* gamma_j */
    mulsd  xmm3, [r8 + 32]             /* gamma_j * p_j */
    divsd  xmm4, xmm3                  /* Z */
    movsd  xmm3, xmm13
    subsd  xmm3, xmm4                  /* 0.75 - Z */
    mulsd  xmm3, xmm15                 /* * 2 */
    minsd  xmm3, xmm10                 /* min(1, ...)  -> inner */

    /* if u_{j+1} < u_{j-1}: f_j = max(a, inner);  otherwise f_j = 1 */
    movsd  xmm1, [r8 + 64]             /* u_{j+1} */
    comisd xmm1, [r8 - 48]             /* compare with u_{j-1} */
    jae    .Lnone                      /* u_{j+1} >= u_{j-1} (or equal) -> f = 1 */
    maxsd  xmm3, xmm2                  /* f = max(a, inner) */
    jmp    .Lhavef
.Lnone:
    movaps xmm3, xmm10                 /* f = 1 */
.Lhavef:

    /* For j >= 1: flat[j-1] = min(f_{j-2}, f_{j-1}, f_j) */
    cmp    r10, 1
    jl     .Lskip
    movaps xmm2, xmm5                  /* f_{j-2} */
    minsd  xmm2, xmm6                  /* min(f_{j-2}, f_{j-1}) */
    minsd  xmm2, xmm3                  /* min(..., f_j) */
    movsd  [rdx], xmm2
    add    rdx, 8
.Lskip:
    /* Slide the window and advance j. */
    movaps xmm5, xmm6                  /* f_{j-2} <- f_{j-1} */
    movaps xmm6, xmm3                  /* f_{j-1} <- f_j */
    add    r8, 56                      /* next cell (7 doubles) */
    inc    r10                         /* j++ */
    cmp    r10, rdi
    jle    .Lloop                      /* while j <= n */
    ret

.Lfend:
    .size spark_flattening, .Lfend - spark_flattening
