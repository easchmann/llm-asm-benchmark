.text
.globl spark_shockdetect
.type spark_shockdetect,@function

spark_shockdetect:
    /* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   %xmm0, 8(%rsp)   /* spill tiny temporarily? we'll just keep in reg */
    /* keep tiny in xmm8 (callee not required to preserve xmm regs; fine) */
    movsd   %xmm0, %xmm8

    xorq    %rcx, %rcx       /* i = 0 */

.Lloop:
    /* cell index offsets: cell j located at rsi + 7*(j+1)*8 bytes */
    /* compute pointers for i-1, i, i+1 */
    leaq    1(%rcx), %rax      /* (i-1)+1 = i */
    imulq   $56, %rax, %r8     /* r8 = offset for cell i-1 base (i*56) */
    addq    %rsi, %r8          /* r8 -> q[i-1] start */

    leaq    2(%rcx), %rax      /* (i)+1 = i+1 */
    imulq   $56, %rax, %r9
    addq    %rsi, %r9          /* r9 -> q[i] start */

    leaq    3(%rcx), %rax      /* (i+1)+1 = i+2 */
    imulq   $56, %rax, %r10
    addq    %rsi, %r10         /* r10 -> q[i+1] start */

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

    movsd   0(%r10), %xmm9    /* rho_{i+1} */
    movsd   8(%r10), %xmm10   /* u_{i+1} */
    movsd   32(%r10), %xmm11  /* p_{i+1} */
    movsd   40(%r10), %xmm12  /* gamma_{i+1} */

    /* compute c_m = sqrt(gamma_m * p_m / max(rho_m, tau)) for each */

    /* cell i-1 */
    maxsd   %xmm8, %xmm0      /* max(rho,tau) */
    mulsd   %xmm2, %xmm3      /* gamma*p */
    divsd   %xmm0, %xmm3      /* gamma*p/max(rho,tau) */
    sqrtsd  %xmm3, %xmm3      /* c_{i-1} */

    /* cell i */
    maxsd   %xmm8, %xmm4
    mulsd   %xmm6, %xmm7
    divsd   %xmm4, %xmm7
    sqrtsd  %xmm7, %xmm7      /* c_i */

    /* cell i+1 */
    maxsd   %xmm8, %xmm9
    mulsd   %xmm11, %xmm12
    divsd   %xmm9, %xmm12
    sqrtsd  %xmm12, %xmm12    /* c_{i+1} */

    /* p_min = min(p_{i-1}, p_i, p_{i+1}) ; xmm2,xmm6,xmm11 hold p values */
    movapd  %xmm2, %xmm13
    minsd   %xmm6, %xmm13
    minsd   %xmm11, %xmm13    /* p_min */

    /* c_min = min(c_{i-1}, c_i, c_{i+1}) : xmm3, xmm7, xmm12 */
    movapd  %xmm3, %xmm14
    minsd   %xmm7, %xmm14
    minsd   %xmm12, %xmm14    /* c_min */

    /* D = 0.5*(u_{i+1} - u_{i-1}) ; xmm10 = u_{i+1}, xmm1 = u_{i-1} */
    subsd   %xmm1, %xmm10
    mulsd   $PT_HALF, %xmm10   /* placeholder, fixed below */

    jmp .Lskip_const
.Lskip_const:

    /* We need a 0.5 constant; load via immediate trick using integer move */
    /* Use movq to load 0.5 double bit pattern into xmm15 */
    movabsq $0x3FE0000000000000, %rax
    movq    %rax, %xmm15

    mulsd   %xmm15, %xmm10     /* D = 0.5*(u_{i+1}-u_{i-1}) */

    /* G = |0.5*(p_{i+1}-p_{i-1})| ; xmm11 = p_{i+1}, xmm2 = p_{i-1} */
    subsd   %xmm2, %xmm11
    mulsd   %xmm15, %xmm11
    /* abs: clear sign bit */
    movabsq $0x7FFFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm0
    andpd   %xmm0, %xmm11      /* G */

    /* threshold1: 0.5 * p_min */
    mulsd   %xmm15, %xmm13     /* xmm13 = 0.5 * p_min now */

    /* threshold2: -0.1 * c_min */
    movabsq $0xBFB999999999999A, %rax  /* -0.1 in double */
    movq    %rax, %xmm0
    mulsd   %xmm0, %xmm14      /* xmm14 = -0.1 * c_min */

    /* cond1: G >= 0.5*p_min  -> xmm11 >= xmm13 */
    xorq    %rax, %rax
    comisd  %xmm13, %xmm11
    setae   %al                /* al = 1 if xmm11 >= xmm13 (unordered->0 due to setae semantics check) */

    /* cond2: D <= -0.1*c_min -> xmm10 <= xmm14 */
    xorq    %r11, %r11
    comisd  %xmm10, %xmm14
    setae   %r11b               /* r11b = 1 if xmm14 >= xmm10, i.e. xmm10 <= xmm14 */

    andl    %r11d, %eax

    movq    %rax, (%rdx, %rcx, 8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

.size spark_shockdetect, .-spark_shockdetect
