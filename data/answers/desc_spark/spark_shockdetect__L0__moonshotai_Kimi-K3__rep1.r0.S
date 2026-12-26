/* spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * System V ABI:  rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Cell j (-1..n) occupies 7 doubles at byte offset 56*(j+1) from q.
 * Field offsets within a cell: DENS=0, VELX=8, VELY=16, VELZ=24,
 * PRES=32, GAMC=40, RHOE=48.
 *
 * For output i, the three cells i-1, i, i+1 sit at r8+0, r8+56, r8+112.
 */

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    test    %rdi, %rdi
    jle     .Ldone

    movsd   .Lhalf(%rip), %xmm6      /* 0.5 */
    movsd   .Ltenth(%rip), %xmm7     /* 0.1 */
    movsd   .Labsmask(%rip), %xmm8   /* 0x7fff... (abs value mask) */

    mov     %rsi, %r8                /* r8 -> cell i-1 (starts at cell -1) */
    xor     %ecx, %ecx               /* i = 0 */

.Lloop:
    /* ---- minp = min(p(i-1), p(i), p(i+1)) ---- */
    movsd   32(%r8), %xmm1           /* p(i-1) */
    minsd   88(%r8), %xmm1           /* p(i)   */
    minsd   144(%r8), %xmm1          /* p(i+1) */

    /* ---- sound speed of cell i-1 : sqrt(g*p/max(r,tiny)) ---- */
    movsd   0(%r8), %xmm2            /* r(i-1) */
    maxsd   %xmm0, %xmm2             /* max(r, tiny) */
    movsd   40(%r8), %xmm3           /* g(i-1) */
    mulsd   32(%r8), %xmm3           /* g*p */
    divsd   %xmm2, %xmm3
    sqrtsd  %xmm3, %xmm3             /* c(i-1) */

    /* ---- sound speed of cell i ---- */
    movsd   56(%r8), %xmm2           /* r(i) */
    maxsd   %xmm0, %xmm2
    movsd   96(%r8), %xmm4           /* g(i) */
    mulsd   88(%r8), %xmm4           /* g*p */
    divsd   %xmm2, %xmm4
    sqrtsd  %xmm4, %xmm4             /* c(i) */

    /* ---- sound speed of cell i+1 ---- */
    movsd   112(%r8), %xmm2          /* r(i+1) */
    maxsd   %xmm0, %xmm2
    movsd   152(%r8), %xmm5          /* g(i+1) */
    mulsd   144(%r8), %xmm5          /* g*p */
    divsd   %xmm2, %xmm5
    sqrtsd  %xmm5, %xmm5             /* c(i+1) */

    /* ---- minc = min of the three sound speeds ---- */
    minsd   %xmm4, %xmm3
    minsd   %xmm5, %xmm3             /* minc */

    /* ---- divv = 0.5*(vx(i+1) - vx(i-1)) ---- */
    movsd   120(%r8), %xmm2
    subsd   8(%r8), %xmm2
    mulsd   %xmm6, %xmm2             /* divv */

    /* ---- gradp = fabs(0.5*(p(i+1) - p(i-1))) ---- */
    movsd   144(%r8), %xmm4
    subsd   32(%r8), %xmm4
    mulsd   %xmm6, %xmm4
    andpd   %xmm8, %xmm4             /* gradp = fabs(...) */

    /* ---- thresholds ---- */
    mulsd   %xmm6, %xmm1             /* 0.5 * minp */
    mulsd   %xmm7, %xmm3             /* 0.1 * minc */
    xorpd   %xmm5, %xmm5
    subsd   %xmm3, %xmm5             /* -(0.1 * minc) */

    /* ---- shock[i] = (gradp >= 0.5*minp) && (-(0.1*minc) >= divv) ---- */
    xor     %eax, %eax
    xor     %r9d, %r9d
    comisd  %xmm1, %xmm4             /* gradp vs 0.5*minp */
    setae   %al                      /* gradp >= 0.5*minp */
    comisd  %xmm2, %xmm5             /* -(0.1*minc) vs divv */
    setae   %r9b                     /* -(0.1*minc) >= divv */
    and     %r9, %rax
    mov     %rax, (%rdx,%rcx,8)      /* shock[i] */

    add     $56, %r8                 /* advance one cell */
    inc     %rcx
    cmp     %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.Lhalf:
    .double 0.5
.Ltenth:
    .double 0.1
.Labsmask:
    .quad   0x7fffffffffffffff
