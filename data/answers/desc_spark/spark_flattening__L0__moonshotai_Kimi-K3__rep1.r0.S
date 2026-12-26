/* spark_flattening(long n, const double *q, double *flat)
 *
 *   rdi = n
 *   rsi = q   (cells -3 .. n+2, 7 doubles per cell)
 *   rdx = flat (n doubles, output)
 *
 * System V AMD64, SSE2 only.  No calls, no callee-saved registers used.
 *
 * Byte offset of Q(c,v) relative to %rax = &cell i (q + 56*(i+3)),
 * with off = 56*(ii-i):
 *   Q(ii-2,PRES)=off-80   Q(ii-1,PRES)=off-24   Q(ii,PRES)=off+32
 *   Q(ii+1,PRES)=off+88   Q(ii+2,PRES)=off+144
 *   Q(ii,GAMC)=off+40     Q(ii-1,VELX)=off-48   Q(ii+1,VELX)=off+64
 */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

/* Evaluate the flattening factor for cell ii = i + (off/56),
   blend with the velocity switch, and fold into m (%xmm15).      */
.macro DO_II off
    /* dp = P(ii+1) - P(ii-1); ad = |dp| */
    movsd   \off+88(%rax), %xmm0
    subsd   \off-24(%rax), %xmm0      /* xmm0 = dp            */
    movaps  %xmm0, %xmm1
    andpd   %xmm14, %xmm1             /* xmm1 = ad            */

    /* dp2 = P(ii+2) - P(ii-2); ad2 = |dp2|; beta = ad/max(ad2,1e-99) */
    movsd   \off+144(%rax), %xmm2
    subsd   \off-80(%rax), %xmm2
    andpd   %xmm14, %xmm2             /* xmm2 = ad2           */
    maxsd   %xmm13, %xmm2             /* max(ad2, 1e-99)      */
    movaps  %xmm1, %xmm3
    divsd   %xmm2, %xmm3              /* xmm3 = beta          */

    /* z = ad / (gamma*pres) */
    movsd   \off+40(%rax), %xmm4
    mulsd   \off+32(%rax), %xmm4      /* gamma * pressure     */
    movaps  %xmm1, %xmm5
    divsd   %xmm4, %xmm5              /* xmm5 = z             */

    /* f = (0.85 - beta)/(0.85-0.75), clamped to [0,1] */
    movaps  %xmm9, %xmm6
    subsd   %xmm3, %xmm6              /* 0.85 - beta          */
    divsd   %xmm10, %xmm6             /* / (0.85-0.75)        */
    minsd   %xmm8, %xmm6              /* f = f < 1 ? f : 1    */
    maxsd   %xmm7, %xmm6              /* f = f > 0 ? f : 0    */

    /* fz = (0.75 - z)/(0.75-0.25) = (0.75 - z)*2, clamped above at 1 */
    movaps  %xmm11, %xmm3
    subsd   %xmm5, %xmm3              /* 0.75 - z             */
    mulsd   %xmm12, %xmm3             /* / 0.5  (== *2 exactly) */
    minsd   %xmm8, %xmm3              /* fz = fz < 1 ? fz : 1 */
    maxsd   %xmm3, %xmm6              /* f = f > fz ? f : fz  */

    /* mask = (vx(ii+1) < vx(ii-1)) ? all-ones : 0 */
    movsd   \off+64(%rax), %xmm0
    cmpltsd \off-48(%rax), %xmm0      /* ordered lt predicate */

    /* f = mask ? f : 1.0 */
    andpd   %xmm0, %xmm6              /* f & mask             */
    andnpd  %xmm8, %xmm0              /* 1.0 & ~mask          */
    orpd    %xmm0, %xmm6

    /* m = m < f ? m : f */
    minsd   %xmm6, %xmm15
.endm

    .p2align 4
spark_flattening:
    /* load floating-point constants */
    movsd   .LC_one(%rip), %xmm8      /* 1.0                  */
    movsd   .LC_085(%rip), %xmm9      /* 0.85                 */
    movsd   .LC_075(%rip), %xmm11     /* 0.75                 */
    movaps  %xmm9, %xmm10
    subsd   %xmm11, %xmm10            /* 0.85-0.75 (C constant) */
    movsd   .LC_two(%rip), %xmm12     /* 2.0                  */
    movsd   .LC_tiny(%rip), %xmm13    /* 1e-99                */
    movsd   .LC_abs(%rip), %xmm14     /* 0x7fff... (fabs mask) */
    xorps   %xmm7, %xmm7              /* 0.0                  */

    leaq    168(%rsi), %rax           /* &cell 0 = q + 56*3   */
    xorl    %ecx, %ecx                /* i = 0                */

    .p2align 4
.Louter:
    movaps  %xmm8, %xmm15             /* m = 1.0              */
    DO_II   -56                       /* ii = i-1             */
    DO_II    0                        /* ii = i               */
    DO_II    56                       /* ii = i+1             */
    movsd   %xmm15, (%rdx)            /* flat[i] = m          */
    addq    $8, %rdx
    addq    $56, %rax                 /* next cell            */
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Louter
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 3
.LC_one:  .double 1.0
.LC_085:  .double 0.85
.LC_075:  .double 0.75
.LC_two:  .double 2.0
.LC_tiny: .double 1e-99
.LC_abs:  .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
