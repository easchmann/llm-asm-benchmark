/* ni_flattening: x86-64 SysV, AT&T syntax
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * q holds n+4 cells (indices -2..n+1), 7 doubles per cell:
 *   DENS=0 VELX=1 VELY=2 VELZ=3 PRES=4 GAMC=5 RHOE=6
 * Q(i,v) = q[7*(i+2)+v]
 *
 * For a given loop index i, let base = q + 56*i (56 = 7*8 bytes per cell).
 * Then:
 *   Q(i-2,PRES) = base+32     Q(i-1,PRES) = base+88
 *   Q(i,  PRES) = base+144    Q(i,  GAMC) = base+152
 *   Q(i,  VELX) = base+120
 *   Q(i+1,PRES) = base+200    Q(i+1,VELX) = base+176
 *   Q(i+2,PRES) = base+256
 */

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.Lc_1e99:
    .double 1e-99
.Lc_085:
    .double 0.85
.Lc_010:
    .double 0.10
.Lc_100:
    .double 1.0
.Lc_000:
    .double 0.0
.Lc_075:
    .double 0.75
.Lc_050:
    .double 0.50

    .text
    .globl ni_flattening
    .type ni_flattening,@function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */

    /* load constants into xmm8..xmm15 (kept live across the whole loop) */
    movsd   .Lc_1e99(%rip), %xmm8
    movsd   .Lc_085(%rip),  %xmm9
    movsd   .Lc_010(%rip),  %xmm10
    movsd   .Lc_100(%rip),  %xmm11
    movsd   .Lc_000(%rip),  %xmm12
    movsd   .Lc_075(%rip),  %xmm13
    movsd   .Lc_050(%rip),  %xmm14
    movapd  .Labsmask(%rip), %xmm15

    movq    %rsi, %r10      /* r10 = base = q + 56*i, starts at i=0 */
    movq    %rdx, %r11      /* r11 = flat + 8*i */
    xorq    %rax, %rax      /* i = 0 */

.Lloop:
    movsd   176(%r10), %xmm0   /* A = Q(i+1,VELX) */
    movsd   120(%r10), %xmm1   /* B = Q(i,VELX)   */
    ucomisd %xmm1, %xmm0       /* flags = A cmp B */
    jae     .Lstore_one        /* if A >= B -> f stays 1.0, result = 1.0 */

    /* ---- condition true branch: A < B ---- */
    movsd   200(%r10), %xmm0   /* dp1 = Q(i+1,PRES) */
    movsd   88(%r10),  %xmm1   /* dp0 = Q(i-1,PRES) */
    subsd   %xmm1, %xmm0       /* xmm0 = dp1 - dp0 */
    andpd   %xmm15, %xmm0      /* xmm0 = |dp| */

    movsd   256(%r10), %xmm1   /* dp2_1 = Q(i+2,PRES) */
    movsd   32(%r10),  %xmm2   /* dp2_0 = Q(i-2,PRES) */
    subsd   %xmm2, %xmm1       /* xmm1 = dp2_1 - dp2_0 */
    andpd   %xmm15, %xmm1      /* xmm1 = |dp2| */

    movapd  %xmm1, %xmm2       /* xmm2 = |dp2| */
    maxsd   %xmm8, %xmm2       /* xmm2 = max(|dp2|, 1e-99) = denom */

    movapd  %xmm0, %xmm3       /* xmm3 = |dp| (copy) */
    divsd   %xmm2, %xmm3       /* xmm3 = b = |dp| / denom */

    movsd   152(%r10), %xmm4   /* gamma */
    movsd   144(%r10), %xmm5   /* pres */
    mulsd   %xmm5, %xmm4       /* xmm4 = gamma*pres */
    movapd  %xmm0, %xmm6       /* xmm6 = |dp| (copy) */
    divsd   %xmm4, %xmm6       /* xmm6 = z = |dp| / (gamma*pres) */

    /* a = clamp((0.85-b)/0.10, 0.0, 1.0) */
    movapd  %xmm9, %xmm1       /* xmm1 = 0.85 */
    subsd   %xmm3, %xmm1       /* xmm1 = 0.85 - b */
    divsd   %xmm10, %xmm1      /* xmm1 = (0.85-b)/0.10 */
    minsd   %xmm11, %xmm1      /* xmm1 = min(a,1.0) */
    maxsd   %xmm12, %xmm1      /* xmm1 = a = max(.,0.0) */

    /* fz = min((0.75-z)/0.50, 1.0) */
    movapd  %xmm13, %xmm2      /* xmm2 = 0.75 */
    subsd   %xmm6, %xmm2       /* xmm2 = 0.75 - z */
    divsd   %xmm14, %xmm2      /* xmm2 = (0.75-z)/0.50 */
    minsd   %xmm11, %xmm2      /* xmm2 = fz = min(.,1.0) */

    /* f = max(a, fz) */
    maxsd   %xmm2, %xmm1       /* xmm1 = f */

    /* result = min(f, 1.0) */
    minsd   %xmm11, %xmm1      /* xmm1 = result */

    movsd   %xmm1, (%r11)
    jmp     .Lnext

.Lstore_one:
    movsd   %xmm11, (%r11)     /* result = 1.0 */

.Lnext:
    addq    $56, %r10
    addq    $8, %r11
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

    ret
    .size ni_flattening, .-ni_flattening
