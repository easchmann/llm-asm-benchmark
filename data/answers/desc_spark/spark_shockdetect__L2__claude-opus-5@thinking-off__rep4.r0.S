    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n
 *   rsi = q      (points to cell -1; cell i at q + 7*(i+1)*8)
 *   xmm0 = tiny
 *   rdx = shock
 *
 * layout per cell: [0]=rho [1]=u [2]=v [3]=w [4]=p [5]=gamma [6]=eint
 */

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    /* xmm7 = tiny (tau) */
    movapd  %xmm0, %xmm7

    /* constants */
    movsd   .Lhalf(%rip), %xmm8        /* 0.5  */
    movsd   .Lmtenth(%rip), %xmm9      /* -0.1 */

    /* rsi currently points at cell -1 (index j=-1).
       We'll keep rcx = pointer to cell (i-1) data, starting at cell -1. */
    movq    %rsi, %rcx
    xorq    %r8, %r8                   /* i = 0 */

    /* Precompute c for cell -1 and cell 0 into xmm10 (c_{i-1}), xmm11 (c_i) */
    /* c_{-1} */
    movsd   40(%rcx), %xmm1            /* gamma */
    mulsd   32(%rcx), %xmm1            /* gamma*p */
    movsd   0(%rcx), %xmm2             /* rho */
    maxsd   %xmm7, %xmm2               /* max(rho,tau) */
    divsd   %xmm2, %xmm1
    sqrtsd  %xmm1, %xmm10              /* c_{i-1} */

    /* c_{0} */
    movsd   40+56(%rcx), %xmm1
    mulsd   32+56(%rcx), %xmm1
    movsd   0+56(%rcx), %xmm2
    maxsd   %xmm7, %xmm2
    divsd   %xmm2, %xmm1
    sqrtsd  %xmm1, %xmm11              /* c_i */

.Lloop:
    /* c_{i+1} */
    movsd   40+112(%rcx), %xmm1
    mulsd   32+112(%rcx), %xmm1
    movsd   0+112(%rcx), %xmm2
    maxsd   %xmm7, %xmm2
    divsd   %xmm2, %xmm1
    sqrtsd  %xmm1, %xmm12              /* c_{i+1} */

    /* c_min = min(c_{i-1}, c_i, c_{i+1}) */
    movapd  %xmm10, %xmm3
    minsd   %xmm11, %xmm3
    minsd   %xmm12, %xmm3              /* xmm3 = c_min */

    /* pressures */
    movsd   32(%rcx), %xmm4            /* p_{i-1} */
    movsd   32+56(%rcx), %xmm5         /* p_i     */
    movsd   32+112(%rcx), %xmm6        /* p_{i+1} */

    /* p_min */
    movapd  %xmm4, %xmm0
    minsd   %xmm5, %xmm0
    minsd   %xmm6, %xmm0               /* xmm0 = p_min */

    /* G_i = |0.5*(p_{i+1} - p_{i-1})| */
    movapd  %xmm6, %xmm1
    subsd   %xmm4, %xmm1
    mulsd   %xmm8, %xmm1
    andpd   .Labsmask(%rip), %xmm1     /* xmm1 = G_i */

    /* threshold: 0.5 * p_min */
    mulsd   %xmm8, %xmm0               /* 0.5*p_min */

    /* D_i = 0.5*(u_{i+1} - u_{i-1}) */
    movsd   8+112(%rcx), %xmm2
    subsd   8(%rcx), %xmm2
    mulsd   %xmm8, %xmm2               /* xmm2 = D_i */

    /* threshold: -0.1 * c_min */
    mulsd   %xmm9, %xmm3               /* -0.1*c_min */

    xorl    %eax, %eax
    xorl    %r9d, %r9d

    /* G_i >= 0.5*p_min  ->  cmpsd/comisd: xmm1 >= xmm0 */
    comisd  %xmm0, %xmm1
    setae   %al                        /* CF=0 and ZF handled: >= */
    /* D_i <= -0.1*c_min  ->  xmm3 >= xmm2 */
    comisd  %xmm2, %xmm3
    setae   %r9b

    /* NaNs cannot occur (rho,p>0, gamma>1), so unordered not a concern */
    andl    %r9d, %eax
    movslq  %eax, %rax
    movq    %rax, (%rdx,%r8,8)

    /* shift sound speeds */
    movapd  %xmm11, %xmm10
    movapd  %xmm12, %xmm11

    addq    $56, %rcx
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

.Ldone:
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.Lhalf:
    .double 0.5
.Lmtenth:
    .double -0.1
    .section .note.GNU-stack,"",@progbits
