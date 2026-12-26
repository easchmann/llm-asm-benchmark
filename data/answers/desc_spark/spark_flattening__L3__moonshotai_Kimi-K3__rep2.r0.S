/* void spark_flattening(long n, const double *q, double *flat)
 *
 * rdi = n, rsi = q, rdx = flat
 * Cell j density lives at q + 56*(j+3) bytes.
 * Offsets from a cell-j pointer (to its density):
 *   p[j+1]=88  p[j-1]=-24  p[j+2]=144  p[j-2]=-80
 *   gamma[j]=40  p[j]=32  vx[j+1]=64  vx[j-1]=-48
 */

/* Evaluate the per-cell value for cell j; %rax -> density of cell j.
 * Result left in \out.  Clobbers xmm0-xmm7. */
.macro COMPVAL out
    movsd    88(%rax), %xmm3        /* p[j+1] */
    subsd   -24(%rax), %xmm3
    andpd   absmask(%rip), %xmm3    /* d = |p[j+1]-p[j-1]| */
    movsd   144(%rax), %xmm1        /* p[j+2] */
    subsd   -80(%rax), %xmm1
    andpd   absmask(%rip), %xmm1    /* |p[j+2]-p[j-2]| */
    maxsd   eps99(%rip), %xmm1      /* denominator >= 1e-99 */
    movapd  %xmm3, %xmm0
    divsd   %xmm1, %xmm0            /* beta = d / denom */
    movsd   40(%rax), %xmm2         /* gamma[j] */
    mulsd   32(%rax), %xmm2         /* gamma[j]*p[j] */
    divsd   %xmm2, %xmm3            /* z = d/(gamma*p) */
    movsd   c085(%rip), %xmm1
    subsd   %xmm0, %xmm1
    divsd   c010(%rip), %xmm1       /* (0.85 - beta)/0.10 */
    pxor    %xmm7, %xmm7
    maxsd   %xmm7, %xmm1            /* clamp low at 0 */
    minsd   cone(%rip), %xmm1       /* clamp high at 1 */
    movsd   c075(%rip), %xmm2
    subsd   %xmm3, %xmm2
    divsd   c050(%rip), %xmm2       /* (0.75 - z)/0.50 */
    minsd   cone(%rip), %xmm2       /* cap at 1 (no low clamp) */
    maxsd   %xmm2, %xmm1            /* value if shock */
    movsd   64(%rax), %xmm4         /* vx[j+1] */
    cmpltsd -48(%rax), %xmm4        /* mask: vx[j+1] < vx[j-1] */
    andpd   %xmm4, %xmm1            /* shock value where converging */
    movapd  %xmm4, %xmm6
    movsd   cone(%rip), %xmm5
    andnpd  %xmm5, %xmm6            /* 1.0 where not converging */
    orpd    %xmm6, %xmm1
    movapd  %xmm1, \out
.endm

    .text
    .p2align 4
    .globl  spark_flattening
    .type   spark_flattening, @function
spark_flattening:
    leaq    168(%rsi), %rax         /* &cell[0].density */
    subq    $56, %rax               /* &cell[-1] */
    COMPVAL %xmm12                  /* val(-1) */
    addq    $56, %rax               /* &cell[0] */
    COMPVAL %xmm13                  /* val(0) */
    xorl    %ecx, %ecx              /* i = 0 */
.L_loop:
    addq    $56, %rax               /* &cell[i+1] */
    COMPVAL %xmm14                  /* val(i+1) */
    movapd  %xmm13, %xmm15
    minsd   %xmm12, %xmm15
    minsd   %xmm14, %xmm15          /* min of the three values */
    movsd   %xmm15, (%rdx,%rcx,8)   /* flat[i] */
    movapd  %xmm13, %xmm12          /* slide the window */
    movapd  %xmm14, %xmm13
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .L_loop
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
eps99:  .double 1e-99
c085:   .double 0.85
c075:   .double 0.75
c010:   .double 0.1
c050:   .double 0.5
cone:   .double 1.0

    .section .note.GNU-stack,"",@progbits
