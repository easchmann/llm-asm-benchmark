/* void ni_flattening(long n, const double *q, double *flat)
 *
 * SysV AMD64 ABI:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *
 * G = 2, 7 doubles per cell, cell i located at q + 7*(i+2) doubles.
 * For a running pointer r8 = q + 56*i (bytes), the fields needed are at
 * fixed byte offsets from r8:
 *   PRES(i+1) = +200   PRES(i-1) = +88
 *   PRES(i+2) = +256   PRES(i-2) = +32
 *   GAMC(i)   = +152   PRES(i)   = +144
 *   VELX(i+1) = +176   VELX(i)   = +120
 */

    .text
    .globl ni_flattening
    .type ni_flattening,@function

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r8          /* r8 = running pointer into q, base + 56*i */

.Lloop:
    /* dp = |Q(i+1,PRES) - Q(i-1,PRES)| */
    movsd   200(%r8), %xmm0
    subsd   88(%r8), %xmm0
    andpd   .Labsmask(%rip), %xmm0

    /* dp2 = |Q(i+2,PRES) - Q(i-2,PRES)|, clamped to > 1e-99 */
    movsd   256(%r8), %xmm1
    subsd   32(%r8), %xmm1
    andpd   .Labsmask(%rip), %xmm1
    movsd   .Leps(%rip), %xmm2
    maxsd   %xmm2, %xmm1

    /* b = dp / dp2 */
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    /* z = dp / (GAMC(i) * PRES(i)) */
    movsd   152(%r8), %xmm3
    mulsd   144(%r8), %xmm3
    movsd   %xmm0, %xmm4
    divsd   %xmm3, %xmm4          /* xmm4 = z */

    /* a = (0.85 - b) / 0.10 ; clamp to [0,1] */
    movsd   .Lc085(%rip), %xmm5
    subsd   %xmm2, %xmm5
    divsd   .Lc010(%rip), %xmm5
    minsd   .Lone(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5          /* xmm5 = a */

    /* default f = 1.0 */
    movsd   .Lone(%rip), %xmm6

    /* if VELX(i+1) < VELX(i) then compute fz and f = max(a, fz) */
    movsd   176(%r8), %xmm7
    movsd   120(%r8), %xmm8
    ucomisd %xmm8, %xmm7
    jb      .Lfz

    jmp     .Lstore

.Lfz:
    movsd   .Lc075(%rip), %xmm7
    subsd   %xmm4, %xmm7
    divsd   .Lc050(%rip), %xmm7
    minsd   .Lone(%rip), %xmm7    /* xmm7 = fz */

    movsd   %xmm5, %xmm6
    maxsd   %xmm7, %xmm6           /* xmm6 = max(a, fz) = f */

.Lstore:
    minsd   .Lone(%rip), %xmm6     /* f = min(f, 1.0) */
    movsd   %xmm6, (%rdx)

    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.Leps:
    .double 1e-99
.Lone:
    .double 1.0
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lc075:
    .double 0.75
.Lc050:
    .double 0.50
