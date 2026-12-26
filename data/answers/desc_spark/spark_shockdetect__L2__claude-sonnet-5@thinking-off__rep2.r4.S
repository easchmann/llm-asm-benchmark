.text
.globl spark_shockdetect
.type spark_shockdetect,@function

spark_shockdetect:
    /* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   %xmm0, %xmm8      /* keep tiny in xmm8 */

    /* constants */
    movabsq $0x3FE0000000000000, %rax   /* 0.5 */
    movq    %rax, %xmm9
    movabsq $0xBFB999999999999A, %rax   /* -0.1 */
    movq    %rax, %xmm10
    movabsq $0x7FFFFFFFFFFFFFFF, %rax   /* abs mask */
    movq    %rax, %xmm11

    xorq    %rcx, %rcx       /* i = 0 */

.Lloop:
    /* cell index offsets: cell j located at rsi + 7*(j+1)*8 bytes = rsi + (j+1)*56 */
    leaq    1(%rcx), %rax      /* idx for cell i-1 */
    imulq   $56, %rax, %rax
    leaq    (%rsi, %rax), %r8  /* r8 -> q[i-1] start */

    leaq    2(%rcx), %rax      /* idx for cell i */
    imulq   $56, %rax, %rax
    leaq    (%rsi, %rax), %r9  /* r9 -> q[i] start */

    leaq    3(%rcx), %rax      /* idx for cell i+1 */
    imulq   $56, %rax, %rax
    leaq    (%rsi, %rax), %r10 /* r10 -> q[i+1] start */

    /* load density, u, pressure, gamma for each of the three cells */
    /* cell m: offsets: 0=density,8=u,16=v,24=w,32=p,40=gamma,48=eint */

    movsd   0(%r8), %xmm0     /* rho_{i-1} */
    movsd   8(%r8), %xmm1     /* u_{i-1} */
    movsd   32(%r8), %xmm2    /* p_{i-1} */
    movsd   40(%r8), %xmm3    /* gamma_{i-1} */

    movsd   0(%r9), %xmm4     /* rho_i */
    movsd   8(%r9), %xmm5     /* u_i */
    movsd   32(%r9), %xmm6    /* p_i */
    movsd   40(%r9), %xmm7    /* gamma_i */

    movsd   0(%r10), %xmm12    /* rho_{i+1} */
    movsd   8(%r10), %xmm13    /* u_{i+1} */
    movsd   32(%r10), %xmm14   /* p_{i+1} */
    movsd   40(%r10), %xmm15   /* gamma_{i+1} */

    /* compute c_m = sqrt(gamma_m * p_m / max(rho_m, tau)) for each */
    /* cell i-1: c -> xmm3 (overwrite gamma_{i-1}) */
    maxsd   %xmm8, %xmm0      /* max(rho,tau) */
    mulsd   %xmm2, %xmm3      /* gamma*p */
    divsd   %xmm0, %xmm3      /* gamma*p/max(rho,tau) */
    sqrtsd  %xmm3, %xmm3      /* c_{i-1} */

    /* cell i: c -> xmm7 */
    maxsd   %xmm8, %xmm4
    mulsd   %xmm6, %xmm7
    divsd   %xmm4, %xmm7
    sqrtsd  %xmm7, %xmm7      /* c_i */

    /* cell i+1: c -> xmm15 */
    maxsd   %xmm8, %xmm12
    mulsd   %xmm14, %xmm15
    divsd   %xmm12, %xmm15
    sqrtsd  %xmm15, %xmm15    /* c_{i+1} */

    /* p_min = min(p_{i-1}, p_i, p_{i+1}) ; xmm2,xmm6,xmm14 hold p values */
    movapd  %xmm2, %xmm0
    minsd   %xmm6, %xmm0
    minsd   %xmm14, %xmm0    /* p_min in xmm0 */

    /* c_min = min(c_{i-1}, c_i, c_{i+1}) : xmm3, xmm7, xmm15 */
    movapd  %xmm3, %xmm4
    minsd   %xmm7, %xmm4
    minsd   %xmm15, %xmm4    /* c_min in xmm4 */

    /* D = 0.5*(u_{i+1} - u_{i-1}) ; xmm13 = u_{i+1}, xmm1 = u_{i-1} */
    subsd   %xmm1, %xmm13
    mulsd   %xmm9, %xmm13     /* D in xmm13 */

    /* G = |0.5*(p_{i+1}-p_{i-1})| ; xmm14 = p_{i+1}, xmm2 = p_{i-1} */
    subsd   %xmm2, %xmm14
    mulsd   %xmm9, %xmm14
    andpd   %xmm11, %xmm14      /* G in xmm14 */

    /* threshold1: 0.5 * p_min */
    mulsd   %xmm9, %xmm0     /* xmm0 = 0.5 * p_min */

    /* threshold2: -0.1 * c_min */
    mulsd   %xmm10, %xmm4      /* xmm4 = -0.1 * c_min */

    /* cond1: G >= 0.5*p_min */
    xorl    %eax, %eax
    comisd  %xmm0, %xmm14
    setae   %al

    /* cond2: D <= -0.1*c_min  <=>  (-0.1*c_min) >= D */
    xorl    %r11d, %r11d
    comisd  %xmm13, %xmm4
    setae   %r11b

    andl    %r11d, %eax
    movq    %rax, (%rdx, %rcx, 8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

.size spark_shockdetect, .-spark_shockdetect
