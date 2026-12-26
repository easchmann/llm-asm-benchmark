/* spark_flattening.S
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n,  rsi = q,  rdx = flat        (System V AMD64 ABI)
 *
 * q layout: cell i (i = -3 .. n+2) occupies q[7*(i+3) .. 7*(i+3)+6]
 *   field v of cell i is at byte offset 56*i + 168 + 8*v from q
 *   (v: 0=density, 1=vx, 2=vy, 3=vz, 4=pressure, 5=gamma, 6=ie)
 * so, with base pointer B = q + 56*i:
 *   p[c]  at B + 200 + 56*(c-i)     vx[c] at B + 176 + 56*(c-i)
 *   gamma[c] at B + 208 + 56*(c-i)
 *
 * For output cell i and each j in {i-1, i, i+1}:
 *   d    = |p[j+1] - p[j-1]|
 *   beta = d / max(|p[j+2] - p[j-2]|, 1e-99)
 *   z    = d / (gamma[j]*p[j])
 *   a    = clamp((0.85 - beta)/(0.85-0.75), 0, 1)
 *   b    = min((0.75 - z)/(0.75-0.25), 1)
 *   val  = (vx[j+1] < vx[j-1]) ? max(a, b) : 1
 * flat[i] = min of the three val's.
 *
 * Uses SSE2 only, calls nothing, no AVX-512.
 */

    .text

/*----------------------------------------------------------------------
 * FLATJ: compute the flattening value for cell j = i-1+(\off/56).
 *   in : r8 = q + 56*i
 *   out: xmm12 (low 64 bits) = val
 *   clobbers xmm0-xmm8, xmm12
 * Byte offsets (\off = 56*(j-(i-1))):
 *   p[j+1]=200  p[j-1]=88  p[j+2]=256  p[j-2]=32  p[j]=144
 *   gamma[j]=152  vx[j+1]=176  vx[j-1]=64   (each + \off)
 *---------------------------------------------------------------------*/
.macro FLATJ off
    /* d = |p[j+1] - p[j-1]| */
    movsd   200+\off(%r8), %xmm0        /* p[j+1]          */
    subsd    88+\off(%r8), %xmm0        /*    - p[j-1]     */
    andpd   Labs_mask(%rip), %xmm0      /* fabs            */
    /* w = max(|p[j+2] - p[j-2]|, 1e-99) */
    movsd   256+\off(%r8), %xmm1        /* p[j+2]          */
    subsd    32+\off(%r8), %xmm1        /*    - p[j-2]     */
    andpd   Labs_mask(%rip), %xmm1
    maxsd   Lc_tiny(%rip), %xmm1        /* >= 1e-99        */
    /* beta = d / w */
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2                /* xmm2 = beta     */
    /* z = d / (gamma[j]*p[j]) */
    movsd   152+\off(%r8), %xmm3        /* gamma[j]        */
    mulsd   144+\off(%r8), %xmm3        /*    * p[j]       */
    divsd   %xmm3, %xmm0                /* xmm0 = z        */
    /* a = clamp((0.85 - beta)/(0.85-0.75), 0, 1) */
    movsd   Lc_085(%rip), %xmm4
    subsd   %xmm2, %xmm4                /* 0.85 - beta     */
    movsd   Lc_085(%rip), %xmm5
    subsd   Lc_075(%rip), %xmm5         /* 0.85 - 0.75 (exact double) */
    divsd   %xmm5, %xmm4
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm4                /* >= 0            */
    minsd   Lc_one(%rip), %xmm4         /* <= 1            */
    /* b = min((0.75 - z)/(0.75-0.25), 1) */
    movsd   Lc_075(%rip), %xmm5
    subsd   %xmm0, %xmm5                /* 0.75 - z        */
    movsd   Lc_075(%rip), %xmm6
    subsd   Lc_025(%rip), %xmm6         /* 0.75 - 0.25 = 0.5 */
    divsd   %xmm6, %xmm5
    minsd   Lc_one(%rip), %xmm5         /* cap at 1        */
    /* val = max(a, b) */
    maxsd   %xmm5, %xmm4
    /* if !(vx[j+1] < vx[j-1]) then val = 1 */
    movsd   176+\off(%r8), %xmm7        /* vx[j+1]         */
    cmpltsd  64+\off(%r8), %xmm7        /* mask = vx[j+1] < vx[j-1] */
    movsd   Lc_one(%rip), %xmm8
    andpd   %xmm7, %xmm4                /*  val & mask     */
    andnpd  %xmm8, %xmm7                /* 1.0  & ~mask    */
    orpd    %xmm7, %xmm4
    movsd   %xmm4, %xmm12
.endm

    .p2align 4
    .globl  spark_flattening
    .type   spark_flattening, @function
spark_flattening:
    testq   %rdi, %rdi
    jle     .Lret                       /* nothing to do if n <= 0    */
    xorl    %ecx, %ecx                  /* i = 0                      */
    movq    %rsi, %r8                   /* r8 = q + 56*i              */
    movq    %rdx, %r9                   /* r9 = &flat[i]              */
    .p2align 4
.Liloop:
    FLATJ   0                           /* j = i-1 -> xmm12           */
    movsd   %xmm12, %xmm13
    FLATJ   56                          /* j = i   -> xmm12           */
    movsd   %xmm12, %xmm14
    FLATJ   112                         /* j = i+1 -> xmm12           */
    movsd   %xmm12, %xmm15
    minsd   %xmm14, %xmm13              /* flat[i] = min of the three */
    minsd   %xmm15, %xmm13
    movsd   %xmm13, (%r9)
    addq    $56, %r8                    /* advance one cell           */
    addq    $8, %r9
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Liloop
.Lret:
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .p2align 3
Lc_one:
    .double 1.0
Lc_tiny:
    .double 1e-99
Lc_085:
    .double 0.85
Lc_075:
    .double 0.75
Lc_025:
    .double 0.25

    .section .note.GNU-stack,"",@progbits
