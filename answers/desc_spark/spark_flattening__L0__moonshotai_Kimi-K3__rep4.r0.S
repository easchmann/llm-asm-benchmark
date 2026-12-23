    .text
    .p2align 4
    .globl spark_flattening
    .type  spark_flattening, @function

/* void spark_flattening(long n, const double *q, double *flat)
   rdi = n, rsi = q, rdx = flat
   Cell stride: 7 doubles = 56 bytes; Q(c,v) at q + 56*(c+3) + 8*v.  */
spark_flattening:
    test    %rdi, %rdi
    jle     .Ldone

    /* ---- constants kept in registers for the whole function ---- */
    movsd   .Lc085(%rip),  %xmm12       /* 0.85            */
    movsd   .Lc075(%rip),  %xmm10       /* 0.75            */
    movsd   .Lc1(%rip),    %xmm13       /* 1.0             */
    movsd   .Lctiny(%rip), %xmm15       /* 1e-99           */
    movaps  .Lmask(%rip),  %xmm8        /* |x| mask        */
    xorpd   %xmm14, %xmm14              /* 0.0             */
    movaps  %xmm12, %xmm11
    subsd   %xmm10, %xmm11              /* 0.85 - 0.75     */
    movaps  %xmm10, %xmm9
    subsd   .Lc025(%rip),  %xmm9        /* 0.75 - 0.25     */

    xorl    %r9d, %r9d                  /* i = 0           */
    lea     168(%rsi), %r8              /* &Q(i, DENS)     */

.Louter:
    movaps  %xmm13, %xmm7               /* m = 1.0         */
    lea     -56(%r8), %r10              /* base of cell ii, start ii=i-1 */
    movl    $3, %r11d                   /* 3 inner steps   */

.Linner:
    /* offsets from cell-ii base: PRES=32, GAMC=40, VELX=8, stride=56 */
    movsd   88(%r10),  %xmm0
    subsd   -24(%r10), %xmm0            /* dp  = P(ii+1) - P(ii-1)   */
    movsd   144(%r10), %xmm1
    subsd   -80(%r10), %xmm1            /* dp2 = P(ii+2) - P(ii-2)   */
    movaps  %xmm0, %xmm2
    andpd   %xmm8, %xmm2                /* ad  = |dp|  */
    andpd   %xmm8, %xmm1                /* ad2 = |dp2| */
    movaps  %xmm1, %xmm3
    maxsd   %xmm15, %xmm3               /* denom = max(ad2, 1e-99)   */
    movaps  %xmm2, %xmm4
    divsd   %xmm3, %xmm4                /* beta = ad / denom         */
    movsd   40(%r10), %xmm5
    mulsd   32(%r10), %xmm5             /* gamma * pressure          */
    divsd   %xmm5, %xmm2                /* z = ad / (gamma*pressure) */

    movaps  %xmm12, %xmm3
    subsd   %xmm4, %xmm3
    divsd   %xmm11, %xmm3               /* f = (0.85-beta)/(0.85-0.75) */
    minsd   %xmm13, %xmm3               /* f = min(f, 1.0) */
    maxsd   %xmm14, %xmm3               /* f = max(f, 0.0) */

    movsd   64(%r10), %xmm0             /* vx(ii+1) */
    ucomisd -48(%r10), %xmm0            /* compare with vx(ii-1) */
    jb      .Lcompress
    movaps  %xmm13, %xmm3               /* f = 1.0 */
    jmp     .Lmerge
.Lcompress:
    movaps  %xmm10, %xmm4
    subsd   %xmm2, %xmm4
    divsd   %xmm9, %xmm4                /* fz = (0.75-z)/(0.75-0.25) */
    minsd   %xmm13, %xmm4               /* fz = min(fz, 1.0) */
    maxsd   %xmm4, %xmm3                /* f = max(f, fz) */
.Lmerge:
    minsd   %xmm3, %xmm7                /* m = min(m, f) */

    add     $56, %r10                   /* next ii */
    subl    $1, %r11d
    jnz     .Linner

    movsd   %xmm7, (%rdx,%r9,8)         /* flat[i] = m */
    add     $56, %r8                    /* next cell */
    add     $1, %r9
    cmp     %rdi, %r9
    jl      .Louter

.Ldone:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.Lmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lc085:  .double 0.85
.Lc075:  .double 0.75
.Lc025:  .double 0.25
.Lc1:    .double 1.0
.Lctiny: .double 1e-99

    .section .note.GNU-stack,"",@progbits
