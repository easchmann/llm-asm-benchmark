/* spark_flattening -- flattening detector, scalar SSE2, no scratch memory.
 *
 * Per cell i we keep rcx = q + 8*7*(i+3) ("c"), so byte offset for value v
 * of cell (i+d) is 8*(7d+v).  For j = i+t (t = -1,0,1) the needed offsets
 * (relative to c) are:
 *   t=-1: p[j+1]=32  p[j-1]=-80  p[j-2]=-136 p[j+2]=88  p[j]=-24
 *         gamma[j]=-16   u[j+1]=8    u[j-1]=-104
 *   t= 0: p[j+1]=88  p[j-1]=-24  p[j-2]=-80  p[j+2]=144 p[j]=32
 *         gamma[j]=40    u[j+1]=64   u[j-1]=-48
 *   t= 1: p[j+1]=144 p[j-1]=32   p[j-2]=-24  p[j+2]=200 p[j]=88
 *         gamma[j]=96    u[j+1]=120  u[j-1]=8
 * m lives in xmm7, (double)(0.85-0.75) lives in xmm6 across the whole run.
 */

    .section .rodata
    .align 16
.Lc085: .double 0.85                  /* offset 0  */
.Lc075: .double 0.75                  /* offset 8  */
.Ltwo:  .double 2.0                   /* offset 16 */
.Leps:  .double 1e-99                 /* offset 24 */
.Lone:  .double 1.0                   /* offset 32 (16-aligned: andnpd mem) */
.Lzero: .double 0.0                   /* offset 40 */
.Labs:  .quad 0x7fffffffffffffff      /* offset 48 (16-aligned: andpd mem)  */
        .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits

    .text
    .globl spark_flattening
    .type  spark_flattening, @function

/* JBLOCK p[j+1], p[j-1], p[j+2], p[j-2], p[j], gamma[j], u[j+1], u[j-1]
 * offsets relative to rcx.  Uses xmm0..xmm5 only; xmm6/xmm7 preserved. */
    .macro JBLOCK p1o, p_1o, p2o, p_2o, pjo, gjo, u1o, u_o
    movsd  \p1o(%rcx), %xmm0          /* p[j+1] */
    subsd  \p_1o(%rcx), %xmm0
    andpd  .Labs(%rip), %xmm0         /* d1 = |p[j+1]-p[j-1]| */
    movsd  \p2o(%rcx), %xmm1          /* p[j+2] */
    subsd  \p_2o(%rcx), %xmm1
    andpd  .Labs(%rip), %xmm1         /* d2 = |p[j+2]-p[j-2]| */
    maxsd  .Leps(%rip), %xmm1         /* max(d2, 1e-99) */
    movsd  %xmm0, %xmm2
    divsd  %xmm1, %xmm2               /* beta = d1 / max(d2, 1e-99) */
    movsd  .Lc085(%rip), %xmm3
    subsd  %xmm2, %xmm3               /* 0.85 - beta */
    divsd  %xmm6, %xmm3               /* / (0.85-0.75) */
    minsd  .Lone(%rip), %xmm3
    maxsd  .Lzero(%rip), %xmm3        /* f1 = max(0, min(1, ...)) */
    movsd  \pjo(%rcx), %xmm1          /* p[j] */
    mulsd  \gjo(%rcx), %xmm1          /* * gamma[j] */
    divsd  %xmm1, %xmm0               /* z = d1 / (gamma[j]*p[j]) */
    movsd  .Lc075(%rip), %xmm4
    subsd  %xmm0, %xmm4               /* 0.75 - z */
    mulsd  .Ltwo(%rip), %xmm4         /* /(0.75-0.25) == *2 (exact: 0.5) */
    minsd  .Lone(%rip), %xmm4         /* f2 = min(1, ...) */
    movsd  \u1o(%rcx), %xmm5          /* u[j+1] */
    cmpltsd \u_o(%rcx), %xmm5         /* mask = u[j+1] < u[j-1] (ordered) */
    maxsd  %xmm4, %xmm3               /* max(f1, f2) */
    andpd  %xmm5, %xmm3               /* steep ? max(f1,f2) : 0 */
    andnpd .Lone(%rip), %xmm5         /* ~mask & 1 */
    orpd   %xmm5, %xmm3               /* f = steep ? max(f1,f2) : 1 */
    minsd  %xmm3, %xmm7               /* m = min(m, f) */
    .endm

/* rdi = n, rsi = q, rdx = flat */
spark_flattening:
    movsd  .Lc085(%rip), %xmm6
    subsd  .Lc075(%rip), %xmm6        /* xmm6 = (double)(0.85 - 0.75) */
    mov    %rsi, %rcx
    add    $168, %rcx                 /* rcx = q + 56*3  (cell 0 base) */
    mov    %rdx, %r8                  /* flat output cursor */
    mov    %rdi, %r11                 /* cell counter */
.Lcell:
    movsd  .Lone(%rip), %xmm7         /* m = 1 */
    JBLOCK 32, -80,  88, -136, -24, -16,   8, -104   /* j = i-1 */
    JBLOCK 88, -24, 144,  -80,  32,  40,  64,  -48   /* j = i   */
    JBLOCK 144, 32, 200,  -24,  88,  96, 120,    8   /* j = i+1 */
    movsd  %xmm7, (%r8)
    add    $8, %r8
    add    $56, %rcx
    dec    %r11
    jnz    .Lcell
    ret
    .size spark_flattening, .-spark_flattening
