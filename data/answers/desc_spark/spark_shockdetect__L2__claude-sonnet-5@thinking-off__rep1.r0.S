/* spark_shockdetect.S
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * q layout: 7 doubles per cell, cell index i stored at q[7*(i+1)+v]
 *   v: 0=rho, 1=u(x-vel), 2=v(y-vel), 3=w(z-vel), 4=p, 5=gamma, 6=eint
 *
 * For each i in [0, n):
 *   c_j = sqrt(gamma_j * p_j / max(rho_j, tiny))  for j in {i-1, i, i+1}
 *   p_min = min(p_{i-1}, p_i, p_{i+1})
 *   c_min = min(c_{i-1}, c_i, c_{i+1})
 *   D_i = 0.5*(u_{i+1} - u_{i-1})
 *   G_i = |0.5*(p_{i+1} - p_{i-1})|
 *   shock_i = (G_i >= 0.5*p_min) && (D_i <= -0.1*c_min) ? 1 : 0
 *
 * SysV AMD64 calling convention:
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 */

    .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function

spark_shockdetect:
    /* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r8          /* r8 = n */
    movq    %rsi, %r9          /* r9 = q base */
    movq    %rdx, %r10         /* r10 = shock base */
    movsd   %xmm0, %xmm8       /* xmm8 = tiny (keep across loop) */

    xorq    %rcx, %rcx         /* rcx = i, loop counter */

.Lloop:
    /* compute base pointer for cell j = i + offset:
       addr(j) = q + 7*(j+1)*8 = q + 56*(j+1)
       We need cells i-1, i, i+1.
    */
    leaq    1(%rcx), %rax      /* rax = i+1 -> used for cell i index+1 = (i)+1 */
    /* cell i   : index (i+1)   -> offset 56*(i+1)
       cell i-1 : index (i)     -> offset 56*i
       cell i+1 : index (i+2)   -> offset 56*(i+2)
    */
    movq    %rcx, %rax
    imulq   $56, %rax, %rax    /* rax = 56*i  -> cell i-1 base offset */
    leaq    (%r9,%rax), %r11   /* r11 = ptr to cell i-1 */
    leaq    56(%r11), %r12     /* r12 = ptr to cell i   */
    leaq    112(%r11), %r13    /* r13 = ptr to cell i+1 */

    /* load densities */
    movsd   (%r11), %xmm0      /* rho_{i-1} */
    movsd   (%r12), %xmm1      /* rho_i */
    movsd   (%r13), %xmm2      /* rho_{i+1} */

    /* load pressures (offset 32 bytes = 4*8) */
    movsd   32(%r11), %xmm3    /* p_{i-1} */
    movsd   32(%r12), %xmm4    /* p_i */
    movsd   32(%r13), %xmm5    /* p_{i+1} */

    /* load gammas (offset 40 bytes = 5*8) */
    movsd   40(%r11), %xmm6    /* gamma_{i-1} */
    movsd   40(%r12), %xmm7    /* gamma_i */
    movsd   40(%r13), %xmm9    /* gamma_{i+1} */

    /* max(rho, tiny) for each */
    maxsd   %xmm8, %xmm0       /* xmm0 = max(rho_{i-1}, tiny) */
    maxsd   %xmm8, %xmm1       /* xmm1 = max(rho_i, tiny) */
    maxsd   %xmm8, %xmm2       /* xmm2 = max(rho_{i+1}, tiny) */

    /* c2 = gamma*p / max(rho,tiny) */
    mulsd   %xmm3, %xmm6       /* xmm6 = gamma_{i-1}*p_{i-1} */
    divsd   %xmm0, %xmm6       /* xmm6 = c2_{i-1} */
    sqrtsd  %xmm6, %xmm6       /* xmm6 = c_{i-1} */

    mulsd   %xmm4, %xmm7       /* xmm7 = gamma_i*p_i */
    divsd   %xmm1, %xmm7       /* xmm7 = c2_i */
    sqrtsd  %xmm7, %xmm7       /* xmm7 = c_i */

    mulsd   %xmm5, %xmm9       /* xmm9 = gamma_{i+1}*p_{i+1} */
    divsd   %xmm2, %xmm9       /* xmm9 = c2_{i+1} */
    sqrtsd  %xmm9, %xmm9       /* xmm9 = c_{i+1} */

    /* c_min = min(c_{i-1}, c_i, c_{i+1}) */
    movapd  %xmm6, %xmm10
    minsd   %xmm7, %xmm10
    minsd   %xmm9, %xmm10      /* xmm10 = c_min */

    /* p_min = min(p_{i-1}, p_i, p_{i+1}) */
    movapd  %xmm3, %xmm11
    minsd   %xmm4, %xmm11
    minsd   %xmm5, %xmm11      /* xmm11 = p_min */

    /* G = |0.5*(p_{i+1} - p_{i-1})| */
    movapd  %xmm5, %xmm12
    subsd   %xmm3, %xmm12      /* p_{i+1} - p_{i-1} */
    mulsd   .Lhalf(%rip), %xmm12
    /* abs via andpd with mask clearing sign bit */
    andpd   .Labsmask(%rip), %xmm12   /* xmm12 = G */

    /* load u (x-velocity) offset 8 bytes */
    movsd   8(%r11), %xmm13     /* u_{i-1} */
    movsd   8(%r13), %xmm14     /* u_{i+1} */

    /* D = 0.5*(u_{i+1} - u_{i-1}) */
    subsd   %xmm13, %xmm14
    mulsd   .Lhalf(%rip), %xmm14   /* xmm14 = D */

    /* threshold1 = 0.5 * p_min */
    movapd  %xmm11, %xmm15
    mulsd   .Lhalf(%rip), %xmm15   /* xmm15 = 0.5*p_min */

    /* compare G >= 0.5*p_min */
    comisd  %xmm15, %xmm12
    jb      .Lnoshock

    /* threshold2 = -0.1 * c_min */
    movapd  %xmm10, %xmm0
    mulsd   .Lnegtenth(%rip), %xmm0   /* xmm0 = -0.1*c_min */

    /* compare D <= -0.1*c_min */
    comisd  %xmm14, %xmm0   /* compare xmm0(threshold) with xmm14(D):
                                 need D <= threshold, i.e. threshold >= D
                                 comisd src, dst sets flags based on dst vs src
                                 Using comisd %xmm14, %xmm0 compares xmm0 vs xmm14:
                                 CF=1 if xmm0 < xmm14 (threshold < D) -> not satisfied
                                 We want D <= threshold i.e. NOT(D > threshold)
                             */
    jb      .Lnoshock        /* if threshold < D, i.e. D > threshold -> no shock */

    movq    $1, %rax
    jmp     .Lstore

.Lnoshock:
    xorq    %rax, %rax

.Lstore:
    movq    %rax, (%r10,%rcx,8)

    incq    %rcx
    cmpq    %r8, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Lhalf:
    .double 0.5
    .align 16
.Lnegtenth:
    .double -0.1
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
