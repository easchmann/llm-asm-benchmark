/* ni_flattening: computes flattening coefficients
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * q cell i (i from -2 to n+1) has 7 doubles at q[7*(i+2)+v]:
 *   v: 0=density,1=xvel,2=yvel,3=zvel,4=pressure,5=gamma,6=intenergy
 *
 * rdi = n, rsi = q, rdx = flat
 */

    .text
    .globl ni_flattening
    .type ni_flattening,@function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* base pointer adjustment: cell i is at q + (i+2)*7*8 = q + i*56 + 112 */
    addq    $112, %rsi

    movsd   .Leta(%rip), %xmm8      /* eta */
    movsd   .Lone(%rip), %xmm9      /* 1.0 */
    movsd   .Lzero(%rip), %xmm10    /* 0.0 */
    movsd   .Linv10(%rip), %xmm11   /* 1/0.10 = 10 for a_i */
    movsd   .Linv50(%rip), %xmm12   /* 1/0.50 = 2 for f_i (Z part) */
    movsd   .Lc85(%rip), %xmm13     /* 0.85 */
    movsd   .Lc75(%rip), %xmm14     /* 0.75 */
    movsd   .Lc25(%rip), %xmm15     /* 0.25 */

    xorq    %rcx, %rcx              /* loop index i */

.Lloop:
    /* compute addresses for cell i-2, i-1, i, i+1, i+2 */
    movq    %rcx, %rax
    imulq   $56, %rax, %rax
    addq    %rsi, %rax              /* rax = &q[i] base (cell i start) */

    /* pressures: offset 4*8=32 within cell */
    movsd   32(%rax), %xmm0         /* p_i */
    movsd   32-56(%rax), %xmm1      /* p_{i-1} */
    movsd   32+56(%rax), %xmm2      /* p_{i+1} */
    movsd   32-112(%rax), %xmm3     /* p_{i-2} */
    movsd   32+112(%rax), %xmm4     /* p_{i+2} */

    /* Delta p = |p_{i+1} - p_{i-1}| */
    movapd  %xmm2, %xmm5
    subsd   %xmm1, %xmm5
    andpd   .Labsmask(%rip), %xmm5  /* xmm5 = Delta p */

    /* denom = max(eta, |p_{i+2}-p_{i-2}|) */
    movapd  %xmm4, %xmm6
    subsd   %xmm3, %xmm6
    andpd   .Labsmask(%rip), %xmm6
    maxsd   %xmm8, %xmm6            /* xmm6 = denom */

    /* b_i = Delta p / denom */
    movapd  %xmm5, %xmm7
    divsd   %xmm6, %xmm7            /* xmm7 = b_i */

    /* gamma_i */
    movsd   40(%rax), %xmm6         /* gamma_i, offset 5*8=40 */
    mulsd   %xmm0, %xmm6            /* gamma_i * p_i */
    movapd  %xmm5, %xmm4
    divsd   %xmm6, %xmm4            /* xmm4 = Z_i = Delta p / (gamma*p) */

    /* a_i = max(0, min(1, (0.85 - b_i)*10)) */
    movapd  %xmm13, %xmm6
    subsd   %xmm7, %xmm6            /* 0.85 - b_i */
    mulsd   %xmm11, %xmm6           /* *10 */
    minsd   %xmm9, %xmm6
    maxsd   %xmm10, %xmm6           /* xmm6 = a_i */

    /* inner = max(a_i, min(1, (0.75 - Z_i)*2)) */
    movapd  %xmm14, %xmm5
    subsd   %xmm4, %xmm5            /* 0.75 - Z_i */
    mulsd   %xmm12, %xmm5           /* *2 */
    minsd   %xmm9, %xmm5
    maxsd   %xmm6, %xmm5            /* xmm5 = inner result */

    /* velocity check: u_{i+1} < u_i ? offset 1*8=8 */
    movsd   8(%rax), %xmm1          /* u_i */
    movsd   8+56(%rax), %xmm2       /* u_{i+1} */

    /* result = (u_{i+1} < u_i) ? inner : 1.0 */
    movapd  %xmm9, %xmm3            /* default 1.0 */
    comisd  %xmm1, %xmm2            /* compare u_{i+1} vs u_i; sets flags: CF set if xmm2<xmm1 */
    jae     .Lstore                 /* if u_{i+1} >= u_i, keep 1.0 */
    movapd  %xmm5, %xmm3            /* else use inner */

.Lstore:
    movsd   %xmm3, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Leta:
    .double 1e-99
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Linv10:
    .double 10.0
.Linv50:
    .double 2.0
.Lc85:
    .double 0.85
.Lc75:
    .double 0.75
.Lc25:
    .double 0.25
