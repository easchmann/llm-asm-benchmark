/* ni_flattening: void ni_flattening(long n, const double *q, double *flat)
 *
 * q layout: 7 doubles per cell, G=2 guard offset.
 * enum { DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6 }
 *
 * SysV AMD64:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *
 * For cell i, base = rax = 7*(i+2) (index in doubles of start of cell i).
 * Offsets (in doubles) from base:
 *   Q(i+1,PRES) = base + 11   -> byte offset 88
 *   Q(i-1,PRES) = base - 3    -> byte offset -24
 *   Q(i+2,PRES) = base + 18   -> byte offset 144
 *   Q(i-2,PRES) = base - 10   -> byte offset -80
 *   Q(i,GAMC)   = base + 5    -> byte offset 40
 *   Q(i,PRES)   = base + 4    -> byte offset 32
 *   Q(i+1,VELX) = base + 8    -> byte offset 64
 *   Q(i,VELX)   = base + 1    -> byte offset 8
 */

    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx                 /* i = 0 */

    movsd   .Lc_1em99(%rip), %xmm8     /* 1e-99 */
    movsd   .Lc_085(%rip), %xmm9       /* 0.85 */
    movsd   .Lc_010(%rip), %xmm10      /* 0.10 */
    movsd   .Lc_075(%rip), %xmm11      /* 0.75 */
    movsd   .Lc_050(%rip), %xmm12      /* 0.50 */
    movsd   .Lc_1_0(%rip), %xmm13      /* 1.0 */
    movsd   .Lc_0_0(%rip), %xmm14      /* 0.0 */
    movapd  .Lc_absmask(%rip), %xmm15  /* abs mask */

.Lloop:
    movq    %rcx, %rax
    addq    $2, %rax
    imulq   $7, %rax, %rax             /* rax = 7*(i+2) */

    /* dp = |Q(i+1,PRES) - Q(i-1,PRES)| */
    movsd   88(%rsi,%rax,8), %xmm0
    movsd   -24(%rsi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
    andpd   %xmm15, %xmm0               /* xmm0 = dp */

    /* dp2 = |Q(i+2,PRES) - Q(i-2,PRES)| */
    movsd   144(%rsi,%rax,8), %xmm1
    movsd   -80(%rsi,%rax,8), %xmm2
    subsd   %xmm2, %xmm1
    andpd   %xmm15, %xmm1               /* xmm1 = dp2 */

    /* denom = max(dp2, 1e-99) */
    maxsd   %xmm8, %xmm1

    /* b = dp / denom */
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2                /* xmm2 = b */

    /* z = dp / (gamc*pres) */
    movsd   40(%rsi,%rax,8), %xmm4      /* gamc */
    movsd   32(%rsi,%rax,8), %xmm5      /* pres */
    mulsd   %xmm5, %xmm4
    movsd   %xmm0, %xmm3
    divsd   %xmm4, %xmm3                /* xmm3 = z */

    /* a = clamp((0.85 - b)/0.10, 0, 1) */
    movsd   %xmm9, %xmm4
    subsd   %xmm2, %xmm4
    divsd   %xmm10, %xmm4
    minsd   %xmm13, %xmm4
    maxsd   %xmm14, %xmm4               /* xmm4 = a */

    /* f = 1.0 */
    movsd   %xmm13, %xmm6

    /* if Q(i+1,VELX) < Q(i,VELX) */
    movsd   64(%rsi,%rax,8), %xmm5
    movsd   8(%rsi,%rax,8), %xmm7
    comisd  %xmm7, %xmm5
    jae     .Lstore

    /* fz = min((0.75 - z)/0.50, 1.0) */
    movsd   %xmm11, %xmm1
    subsd   %xmm3, %xmm1
    divsd   %xmm12, %xmm1
    minsd   %xmm13, %xmm1               /* xmm1 = fz */

    /* f = max(a, fz) */
    movsd   %xmm4, %xmm6
    maxsd   %xmm1, %xmm6                /* xmm6 = max(a, fz) */

.Lstore:
    minsd   %xmm13, %xmm6               /* f = min(f, 1.0) */
    movsd   %xmm6, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Lc_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lc_1em99:
    .double 1.0e-99
.Lc_085:
    .double 0.85
.Lc_010:
    .double 0.10
.Lc_075:
    .double 0.75
.Lc_050:
    .double 0.50
.Lc_1_0:
    .double 1.0
.Lc_0_0:
    .double 0.0
