/* ---------------------------------------------------------------------------
   void spark_flattening(long n, const double *q, double *flat)

   Computes flattening coefficients for cells 0..n-1.

   All values are scalar doubles processed with SSE2 only.

   Loop logic: f_j is needed for j in [-1, n] (since flat[i] = min of f for
   j = i-1, i, i+1).  f_j is computed once in a sliding-window fashion:
     flat[j-1] = min(f_{j-2}, f_{j-1}, f_j)   for j = 1 .. n
   with f_{j-2}, f_{j-1}, f_j kept in %xmm5, %xmm6, %xmm3.

   Register map (per iteration, %r8 = q + 56*(j+1), base address of cell j):
     %r8  + 32 : p_j        %r8  + 40 : gamma_j
     %r8  - 48 : u_{j-1}    %r8  + 64 : u_{j+1}
     %r8  - 24 : p_{j-1}    %r8  + 88 : p_{j+1}
     %r8  - 80 : p_{j-2}    %r8 + 144 : p_{j+2}
     %xmm0 : |dp| / b       %xmm1 : |p_{j+2}-p_{j-2}| / den / u_{j+1}
     %xmm2 : a              %xmm3 : Z-computation / inner / f_j
     %xmm4 : dp (saved copy)
     %xmm5 : f_{j-2}   %xmm6 : f_{j-1}
     %xmm8 : |sign| mask   %xmm9 : eta   %xmm10: 1.0   %xmm11: 0.0
     %xmm12: 0.85   %xmm13: 0.75   %xmm14: 10.0   %xmm15: 2.0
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
    /* %rdi = n, %rsi = q, %rdx = flat */

    /* Load constants once. */
    movapd .Labsmask(%rip), %xmm8      /* absolute-value mask */
    movsd  .Leta(%rip), %xmm9          /* eta = 1e-99 */
    movsd  .Lone(%rip), %xmm10         /* 1.0 */
    xorpd  %xmm11, %xmm11              /* 0.0 */
    movsd  .Lc085(%rip), %xmm12        /* 0.85 */
    movsd  .Lc075(%rip), %xmm13        /* 0.75 */
    movsd  .Lcten(%rip), %xmm14        /* 10.0  (1 / (0.85-0.75)) */
    movsd  .Lctwo(%rip), %xmm15        /* 2.0   (1 / (0.75-0.25)) */

    /* %r8 points to cell j, starting at j = -1 (byte offset 56*(j+3) = 112). */
    lea    112(%rsi), %r8
    mov    $-1, %r10                   /* j */
    movaps %xmm10, %xmm5               /* f_{j-2} placeholder, unused until j >= 1 */
    movaps %xmm10, %xmm6               /* f_{j-1} placeholder, unused until j >= 1 */

.Lloop:
    /* dp = |p_{j+1} - p_{j-1}| */
    movsd  88(%r8), %xmm0              /* p_{j+1} */
    subsd  -24(%r8), %xmm0             /* - p_{j-1} */
    andpd  %xmm8, %xmm0                /* |dp| */
    movaps %xmm0, %xmm4                /* save dp (needed for Z) */

    /* den = max(eta, |p_{j+2} - p_{j-2}|);  b = dp / den */
    movsd  144(%r8), %xmm1             /* p_{j+2} */
    subsd  -80(%r8), %xmm1             /* - p_{j-2} */
    andpd  %xmm8, %xmm1                /* |...| */
    maxsd  %xmm9, %xmm1                /* max(eta, |...|) */
    divsd  %xmm1, %xmm0                /* b = dp / den */

    /* a = max(0, min(1, (0.85 - b) * 10)) */
    movaps %xmm12, %xmm2
    subsd  %xmm0, %xmm2                /* 0.85 - b */
    mulsd  %xmm14, %xmm2               /* * 10 */
    minsd  %xmm10, %xmm2               /* min(1, ...) */
    maxsd  %xmm11, %xmm2               /* max(0, ...)  -> a */

    /* Z = dp / (gamma_j * p_j);  inner = min(1, (0.75 - Z) * 2) */
    movsd  40(%r8), %xmm3              /* gamma_j */
    mulsd  32(%r8), %xmm3              /* gamma_j * p_j */
    divsd  %xmm3, %xmm4                /* Z */
    movaps %xmm13, %xmm3
    subsd  %xmm4, %xmm3                /* 0.75 - Z */
    mulsd  %xmm15, %xmm3               /* * 2 */
    minsd  %xmm10, %xmm3               /* min(1, ...)  -> inner */

    /* if u_{j+1} < u_{j-1}: f_j = max(a, inner);  otherwise f_j = 1 */
    movsd  64(%r8), %xmm1              /* u_{j+1} */
    comisd -48(%r8), %xmm1             /* compare with u_{j-1} */
    jae    .Lnone                      /* u_{j+1} >= u_{j-1} (or equal) -> f = 1 */
    maxsd  %xmm2, %xmm3                /* f = max(a, inner) */
    jmp    .Lhavef
.Lnone:
    movaps %xmm10, %xmm3               /* f = 1 */
.Lhavef:

    /* For j >= 1: flat[j-1] = min(f_{j-2}, f_{j-1}, f_j) */
    cmp    $1, %r10
    jl     .Lskip
    movaps %xmm5, %xmm2                /* f_{j-2} */
    minsd  %xmm6, %xmm2                /* min(f_{j-2}, f_{j-1}) */
    minsd  %xmm3, %xmm2                /* min(..., f_j) */
    movsd  %xmm2, (%rdx)
    add    $8, %rdx
.Lskip:
    /* Slide the window and advance j. */
    movaps %xmm6, %xmm5                /* f_{j-2} <- f_{j-1} */
    movaps %xmm3, %xmm6                /* f_{j-1} <- f_j */
    add    $56, %r8                    /* next cell (7 doubles) */
    inc    %r10                        /* j++ */
    cmp    %rdi, %r10
    jle    .Lloop                      /* while j <= n */
    ret

.Lfend:
    .size spark_flattening, .Lfend - spark_flattening
