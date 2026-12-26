/*
 * spark_flattening(long n, const double *q, double *flat)
 *
 * Computes the "flattening" coefficient for each of n cells.
 *
 * Q(i,v) = q[7*(i+3)+v], G=3, fields:
 *   DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6
 *
 * For each i, m starts at 1.0 and is reduced over ii in {i-1, i, i+1}
 * exactly as in the reference C loop.
 *
 * Address of Q(ii,v) = rsi + 56*ii + 168 + 8*v.
 * Inner loop keeps rax = rsi + 56*ii so all field accesses are
 * constant offsets:
 *   Q(ii+2,PRES)=+312  Q(ii+1,PRES)=+256  Q(ii+1,VELX)=+232
 *   Q(ii,GAMC)  =+208  Q(ii,PRES)  =+200  Q(ii-1,PRES)=+144
 *   Q(ii-1,VELX)=+120  Q(ii-2,PRES)=+88
 *
 * GNU assembler (AT&T), x86-64 System V, AVX only (no AVX-512).
 */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
    .balign 16
spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    mov     %rdi, %r10                  /* r10 = n */
    xor     %r8d, %r8d                  /* r8  = i = 0 */
.Louter:
    lea     (%r8,%r8,2), %r9            /* r9  = 3*i */
    lea     (%r8,%r9,2), %r9            /* r9  = 7*i */
    lea     -56(%rsi,%r9,8), %rax       /* rax = q + 56*ii, ii = i-1 */
    vmovsd  CONE(%rip), %xmm0           /* m = 1.0 */
    mov     $3, %ecx
.Linner:
    /* dp  = Q(ii+1,PRES) - Q(ii-1,PRES) */
    vmovsd  256(%rax), %xmm1
    vsubsd  144(%rax), %xmm1, %xmm1         /* xmm1 = dp  */
    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    vmovsd  312(%rax), %xmm2
    vsubsd  88(%rax),  %xmm2, %xmm2         /* xmm2 = dp2 */
    /* ad = |dp|, ad2 = |dp2| */
    vandpd  ABITS(%rip), %xmm1, %xmm1
    vandpd  ABITS(%rip), %xmm2, %xmm2
    vmovapd %xmm1, %xmm4                    /* xmm4 = ad (needed again for z) */
    /* beta = ad / max(ad2, 1e-99) */
    vmaxsd  CTINY(%rip), %xmm2, %xmm3       /* xmm3 = max(ad2, 1e-99) */
    vdivsd  %xmm3, %xmm4, %xmm2             /* xmm2 = beta */
    /* f = (0.85 - beta) / (0.85 - 0.75), clamped to [0,1] */
    vmovsd  C085(%rip), %xmm5
    vsubsd  %xmm2, %xmm5, %xmm2             /* xmm2 = 0.85 - beta */
    vdivsd  CDEN1(%rip), %xmm2, %xmm2       /* xmm2 = (0.85-beta)/(0.85-0.75) */
    vminsd  CONE(%rip), %xmm2, %xmm5        /* f = min(f, 1.0) */
    vmaxsd  CZERO(%rip), %xmm5, %xmm5       /* f = max(f, 0.0) */
    /* z = ad / (Q(ii,GAMC) * Q(ii,PRES)) */
    vmovsd  208(%rax), %xmm3                /* gamc */
    vmulsd  200(%rax), %xmm3, %xmm3         /* gamc * pres */
    vdivsd  %xmm3, %xmm4, %xmm3             /* xmm3 = z */
    /* direction test: Q(ii+1,VELX) < Q(ii-1,VELX) ? */
    vmovsd  120(%rax), %xmm1                /* V(ii-1) */
    vcomisd 232(%rax), %xmm1                /* flags: xmm1 vs V(ii+1) */
    ja      .Lfz                            /* V(ii-1) > V(ii+1)  -> rarefaction */
    /* shock/compression side: f = 1.0 */
    vmovsd  CONE(%rip), %xmm2
    jmp     .Lmin
.Lfz:
    /* fz = (0.75 - z) / (0.75 - 0.25), clamped above by 1 (no lower clamp) */
    vmovsd  C075(%rip), %xmm2
    vsubsd  %xmm3, %xmm2, %xmm2             /* xmm2 = 0.75 - z */
    vdivsd  CDEN2(%rip), %xmm2, %xmm2       /* xmm2 = fz */
    vminsd  CONE(%rip), %xmm2, %xmm2        /* fz = min(fz, 1.0) */
    vmaxsd  %xmm5, %xmm2, %xmm2             /* f = max(f, fz) */
.Lmin:
    vminsd  %xmm2, %xmm0, %xmm0             /* m = min(m, f) */
    add     $56, %rax                       /* advance to next ii */
    dec     %ecx
    jne     .Linner
    vmovsd  %xmm0, (%rdx)                   /* flat[i] = m */
    add     $8, %rdx
    inc     %r8
    cmp     %r8, %r10
    jne     .Louter
    ret
    .size   spark_flattening, . - spark_flattening

    .section .rodata
    .balign 16
ABITS:  .quad   0x7fffffffffffffff, 0x7fffffffffffffff  /* abs mask (16B) */
CONE:   .quad   0x3ff0000000000000                      /* 1.0 */
CZERO:  .quad   0x0000000000000000                      /* 0.0 */
C085:   .quad   0x3feb333333333333                      /* 0.85 */
CDEN1:  .quad   0x3fb9999999999998                      /* (double)0.85 - (double)0.75, exact double result */
C075:   .quad   0x3fe8000000000000                      /* 0.75 */
CDEN2:  .quad   0x3fe0000000000000                      /* 0.75 - 0.25 == 0.5 (exact) */
CTINY:  .double 1e-99
