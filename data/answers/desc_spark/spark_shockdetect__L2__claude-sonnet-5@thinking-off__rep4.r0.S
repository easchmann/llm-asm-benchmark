/* call-id: 371372 */
.text
.globl spark_shockdetect
.type spark_shockdetect,@function

/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * rdi = n
 * rsi = q
 * xmm0 = tiny
 * rdx = shock
 *
 * cell i: q + 7*(i+1)*8 = q + 56*(i+1) bytes
 * fields: 0=rho,1=u,2=v,3=w,4=p,5=gamma,6=e
 *
 * c_j = sqrt(gamma_j * p_j / max(rho_j, tiny))
 *
 * For i in [0,n):
 *   p_min = min(p[i-1], p[i], p[i+1])
 *   c_min = min(c[i-1], c[i], c[i+1])
 *   D = 0.5*(u[i+1]-u[i-1])
 *   G = |0.5*(p[i+1]-p[i-1])|
 *   shock[i] = (G >= 0.5*p_min) && (D <= -0.1*c_min) ? 1 : 0
 */

spark_shockdetect:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r15          /* n */
    movq    %rsi, %r12          /* q */
    movq    %rdx, %r13          /* shock */
    movsd   %xmm0, %xmm15       /* tiny kept in xmm15 */

    testq   %r15, %r15
    jle     .Ldone

    xorq    %r14, %r14          /* i = 0 */

.Lloop:
    /* compute cell index pointers for i-1, i, i+1 */
    /* addr(cell k) = q + 56*(k+1) */
    leaq    1(%r14), %rax       /* i+1 -> for cell i, offset = i+1 */
    /* cell i-1: offset = i   -> q + 56*i
       cell i  : offset = i+1 -> q + 56*(i+1)
       cell i+1: offset = i+2 -> q + 56*(i+2)
    */
    movq    %r14, %rbx
    imulq   $56, %rbx, %rbx
    addq    %r12, %rbx          /* rbx = base for cell i-1: q + 56*i */

    /* cell i-1 pointer = rbx */
    /* cell i   pointer = rbx + 56 */
    /* cell i+1 pointer = rbx + 112 */

    /* load p for i-1, i, i+1 */
    movsd   32(%rbx), %xmm0        /* p[i-1] */
    movsd   32+56(%rbx), %xmm1     /* p[i] */
    movsd   32+112(%rbx), %xmm2    /* p[i+1] */

    /* p_min = min(p[i-1],p[i],p[i+1]) */
    movapd  %xmm0, %xmm3
    minsd   %xmm1, %xmm3
    minsd   %xmm2, %xmm3            /* xmm3 = p_min */

    /* G = |0.5*(p[i+1]-p[i-1])| */
    movapd  %xmm2, %xmm4
    subsd   %xmm0, %xmm4
    mulsd   .Lhalf(%rip), %xmm4
    andpd   .Labs_mask(%rip), %xmm4  /* xmm4 = G */

    /* load u for i-1, i+1 */
    movsd   8(%rbx), %xmm5          /* u[i-1] */
    movsd   8+112(%rbx), %xmm6      /* u[i+1] */
    subsd   %xmm5, %xmm6
    mulsd   .Lhalf(%rip), %xmm6     /* xmm6 = D */

    /* compute c for i-1, i, i+1 */
    /* c_j = sqrt(gamma_j*p_j/max(rho_j,tiny)) */

    /* cell i-1 */
    movsd   0(%rbx), %xmm7          /* rho[i-1] */
    maxsd   %xmm15, %xmm7
    movsd   40(%rbx), %xmm8         /* gamma[i-1] */
    mulsd   %xmm0, %xmm8            /* gamma*p */
    divsd   %xmm7, %xmm8
    sqrtsd  %xmm8, %xmm8            /* c[i-1] */

    /* cell i */
    movsd   0+56(%rbx), %xmm9       /* rho[i] */
    maxsd   %xmm15, %xmm9
    movsd   40+56(%rbx), %xmm10     /* gamma[i] */
    mulsd   %xmm1, %xmm10
    divsd   %xmm9, %xmm10
    sqrtsd  %xmm10, %xmm10           /* c[i] */

    /* cell i+1 */
    movsd   0+112(%rbx), %xmm11     /* rho[i+1] */
    maxsd   %xmm15, %xmm11
    movsd   40+112(%rbx), %xmm12    /* gamma[i+1] */
    mulsd   %xmm2, %xmm12
    divsd   %xmm11, %xmm12
    sqrtsd  %xmm12, %xmm12           /* c[i+1] */

    /* c_min = min(c[i-1], c[i], c[i+1]) */
    movapd  %xmm8, %xmm13
    minsd   %xmm10, %xmm13
    minsd   %xmm12, %xmm13           /* xmm13 = c_min */

    /* condition 1: G >= 0.5*p_min */
    movapd  %xmm3, %xmm14
    mulsd   .Lhalf(%rip), %xmm14     /* 0.5*p_min */
    comisd  %xmm14, %xmm4            /* compare G vs 0.5*p_min: sets flags for xmm4 ? xmm14 */
    setae   %al                      /* al = 1 if G >= 0.5*p_min */

    /* condition 2: D <= -0.1*c_min */
    movapd  %xmm13, %xmm0
    mulsd   .Lneg_tenth(%rip), %xmm0 /* -0.1*c_min */
    comisd  %xmm6, %xmm0             /* compare xmm0 (= -0.1*c_min) vs D: need D <= xmm0
                                         comisd a,b computes flags for b ? a (b is dest? actually comisd src,dst compares dst to src)
                                         Instruction: comisd src, dst  -> compares dst to src, sets flags like dst-src
                                         We want D <= (-0.1*c_min) i.e. dst=D, src=(-0.1*c_min)? Let's redo carefully below.
                                      */
    setbe   %cl                      /* placeholder, recomputed below properly */

    /* Redo condition 2 properly:
       comisd src, dst sets flags based on dst compared to src (dst - src).
       We want to test D <= threshold  (threshold = -0.1*c_min)
       i.e. dst=D, src=threshold => flags reflect D - threshold
       setbe gives CF=1 or ZF=1 -> dst <= src -> D <= threshold : correct with setbe
       So: comisd threshold, D  (src=threshold in xmm reg, dst=D)
    */
    comisd  %xmm0, %xmm6              /* dst=xmm6(D), src=xmm0(threshold) */
    setbe   %cl                       /* cl = 1 if D <= threshold */

    andb    %cl, %al                  /* al = cond1 && cond2 */
    movzbl  %al, %eax
    movq    %rax, (%r13,%r14,8)

    incq    %r14
    cmpq    %r15, %r14
    jl      .Lloop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size spark_shockdetect, .-spark_shockdetect

.section .rodata
.align 16
.Lhalf:
    .double 0.5
.align 16
.Lneg_tenth:
    .double -0.1
.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
