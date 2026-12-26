/* call-id: 984479 */
.text
.globl spark_shockdetect
.type spark_shockdetect,@function

/*
void spark_shockdetect(long n, const double *q, double tiny, long *shock)

rdi = n
rsi = q
xmm0 = tiny
rdx = shock

q cell i (range -1..n) is at q + 7*(i+1)*8 bytes = q + (i+1)*56 bytes
values per cell: 0 density, 1 xvel, 2 yvel, 3 zvel, 4 pressure, 5 gamma, 6 eint

We loop i = 0 .. n-1
need cells i-1, i, i+1
*/

spark_shockdetect:
    test    %rdi, %rdi
    jle     .Ldone

    /* save tiny in xmm15 */
    movsd   %xmm0, %xmm15

    xor     %rcx, %rcx            /* i = 0 */

    /* base pointer to cell -1: q itself is cell -1 (since cell i is at q + (i+1)*56) */
    movq    %rsi, %r8             /* r8 = q (pointer to cell -1 data) */

.Lloop:
    /* compute pointers:
       cell (i-1) at q + i*56
       cell (i)   at q + (i+1)*56
       cell (i+1) at q + (i+2)*56
    */
    movq    %rcx, %rax
    imulq   $56, %rax, %rax
    leaq    (%rsi, %rax), %r9     /* r9 = &cell(i-1) */
    leaq    56(%r9), %r10         /* r10 = &cell(i) */
    leaq    112(%r9), %r11        /* r11 = &cell(i+1) */

    /* load pressures */
    movsd   32(%r9), %xmm1        /* p(i-1) */
    movsd   32(%r10), %xmm2       /* p(i) */
    movsd   32(%r11), %xmm3       /* p(i+1) */

    /* half pressure diff = 0.5*(p(i+1)-p(i-1)) ; use abs */
    movapd  %xmm3, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   .Lhalf(%rip), %xmm4
    /* abs value */
    movapd  %xmm4, %xmm5
    andpd   .Labsmask(%rip), %xmm5   /* xmm5 = |halfdp| */

    /* min pressure among p(i-1), p(i), p(i+1) */
    movapd  %xmm1, %xmm6
    minsd   %xmm2, %xmm6
    minsd   %xmm3, %xmm6
    mulsd   .Lhalf(%rip), %xmm6     /* 0.5*minp */

    /* condition1: xmm5 >= xmm6  -> compare xmm5 < xmm6 fails */
    comisd  %xmm6, %xmm5
    setae   %r12b                  /* r12b = 1 if xmm5 >= xmm6 */

    /* x-velocities */
    movsd   8(%r9), %xmm1          /* u(i-1) */
    movsd   8(%r11), %xmm2         /* u(i+1) */
    movapd  %xmm2, %xmm3
    subsd   %xmm1, %xmm3
    mulsd   .Lhalf(%rip), %xmm3    /* halfdu = 0.5*(u(i+1)-u(i-1)) */

    /* compute sound speeds for the three cells, take min */
    /* soundspeed(cell) = sqrt(gamma*p/density_eff) */
    /* cell i-1 */
    movsd   0(%r9), %xmm4          /* density */
    movsd   32(%r9), %xmm5         /* pressure */
    movsd   40(%r9), %xmm6         /* gamma */
    movapd  %xmm15, %xmm7
    comisd  %xmm4, %xmm7           /* compare tiny vs density: tiny > density? */
    /* we want max(density, tiny) effectively used when density<tiny use tiny */
    maxsd   %xmm15, %xmm4          /* xmm4 = max(density, tiny) -- same as using tiny if density<tiny */
    mulsd   %xmm5, %xmm6           /* gamma*p */
    divsd   %xmm4, %xmm6           /* gamma*p/density_eff */
    sqrtsd  %xmm6, %xmm6
    movapd  %xmm6, %xmm8           /* xmm8 = cs(i-1) */

    /* cell i */
    movsd   0(%r10), %xmm4
    movsd   32(%r10), %xmm5
    movsd   40(%r10), %xmm6
    maxsd   %xmm15, %xmm4
    mulsd   %xmm5, %xmm6
    divsd   %xmm4, %xmm6
    sqrtsd  %xmm6, %xmm6
    minsd   %xmm6, %xmm8

    /* cell i+1 */
    movsd   0(%r11), %xmm4
    movsd   32(%r11), %xmm5
    movsd   40(%r11), %xmm6
    maxsd   %xmm15, %xmm4
    mulsd   %xmm5, %xmm6
    divsd   %xmm4, %xmm6
    sqrtsd  %xmm6, %xmm6
    minsd   %xmm6, %xmm8           /* xmm8 = min sound speed */

    mulsd   .Lnegpoint1(%rip), %xmm8   /* xmm8 = -0.1 * mincs */

    /* condition2: halfdu <= xmm8 */
    comisd  %xmm8, %xmm3           /* compare halfdu(xmm3) with threshold(xmm8) */
    setbe   %r13b                  /* 1 if halfdu <= threshold */

    and     %r12b, %r13b           /* combine both conditions */
    movzbl  %r13b, %eax
    movq    %rax, (%rdx, %rcx, 8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Lhalf:
    .double 0.5
.align 8
.Lnegpoint1:
    .double -0.1
