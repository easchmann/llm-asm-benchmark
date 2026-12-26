/* void ni_flattening(long n, const double *q, double *flat)
 *
 *   rdi = n       (loop counter, destroyed)
 *   rsi = q       (advanced 56 bytes per cell)
 *   rdx = flat    (advanced 8 bytes per cell)
 *
 * Only volatile registers are used; no stack, no calls.
 * With rsi pointing at q[7*i] (== Q(i-2, DENS)) the interesting slots are:
 *   Q(i-2,PRES)=32  Q(i-1,PRES)=88  Q(i,VELX)=120  Q(i,PRES)=144
 *   Q(i,GAMC)=152   Q(i+1,VELX)=176 Q(i+1,PRES)=200 Q(i+2,PRES)=256
 */

    .text
    .p2align 4
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    /* Load constants into xmm8..xmm15 (all xmm are caller-saved in SysV) */
    pxor    %xmm8, %xmm8              /* 0.0                         */
    movsd   .LC_half(%rip), %xmm9     /* 0.50                        */
    movsd   .LC_075(%rip),  %xmm10    /* 0.75                        */
    movsd   .LC_010(%rip),  %xmm11    /* 0.10                        */
    movsd   .LC_085(%rip),  %xmm12    /* 0.85                        */
    movsd   .LC_one(%rip),  %xmm13    /* 1.0                         */
    movsd   .LC_tiny(%rip), %xmm14    /* 1e-99                       */
    pcmpeqd %xmm15, %xmm15
    psrlq   $1, %xmm15                /* abs mask: 0x7fff... per qword */

    .p2align 4
.Lloop:
    /* dp = |Q(i+1,PRES) - Q(i-1,PRES)| */
    movsd   200(%rsi), %xmm0
    subsd   88(%rsi), %xmm0
    andpd   %xmm15, %xmm0

    /* dp2 = |Q(i+2,PRES) - Q(i-2,PRES)| */
    movsd   256(%rsi), %xmm1
    subsd   32(%rsi), %xmm1
    andpd   %xmm15, %xmm1

    /* denom = dp2 > 1e-99 ? dp2 : 1e-99   (maxsd matches the ternary) */
    maxsd   %xmm14, %xmm1

    /* b = dp / denom */
    movaps  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    /* a = (0.85 - b) / 0.10 */
    movaps  %xmm12, %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm11, %xmm3

    minsd   %xmm13, %xmm3             /* a = a < 1.0 ? a : 1.0       */
    maxsd   %xmm8, %xmm3              /* a = a > 0.0 ? a : 0.0       */

    movaps  %xmm13, %xmm4             /* f = 1.0                     */

    /* if (Q(i+1,VELX) < Q(i,VELX)) ... */
    movsd   176(%rsi), %xmm5          /* vx1 = Q(i+1,VELX)           */
    movsd   120(%rsi), %xmm6          /* vx0 = Q(i,  VELX)           */
    comisd  %xmm5, %xmm6              /* flags for vx0 vs vx1        */
    jbe     .Lstore                   /* skip unless vx1 < vx0 (ordered) */

    /* z = dp / (Q(i,GAMC) * Q(i,PRES)) */
    movsd   152(%rsi), %xmm7
    mulsd   144(%rsi), %xmm7
    movaps  %xmm0, %xmm2
    divsd   %xmm7, %xmm2

    /* fz = (0.75 - z) / 0.50 */
    movaps  %xmm10, %xmm7
    subsd   %xmm2, %xmm7
    divsd   %xmm9, %xmm7
    minsd   %xmm13, %xmm7             /* fz = fz < 1.0 ? fz : 1.0    */

    movaps  %xmm3, %xmm4
    maxsd   %xmm7, %xmm4              /* f = a > fz ? a : fz         */

.Lstore:
    minsd   %xmm13, %xmm4             /* flat[i] = f < 1.0 ? f : 1.0 */
    movsd   %xmm4, (%rdx)

    addq    $56, %rsi                 /* next cell (7 doubles)       */
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
.LC_one:  .double 1.0
.LC_tiny: .double 1.0e-99
.LC_085:  .double 0.85
.LC_010:  .double 0.1
.LC_075:  .double 0.75
.LC_half: .double 0.5

    .section .note.GNU-stack,"",@progbits
