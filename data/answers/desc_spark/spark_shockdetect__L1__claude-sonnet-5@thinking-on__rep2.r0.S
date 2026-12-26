/* x86-64 AT&T syntax implementation of spark_shockdetect
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * SysV AMD64 calling convention:
 *   rdi = n
 *   rsi = q
 *   xmm0 = tiny
 *   rdx = shock
 *
 * Cell layout: 7 doubles per cell (rho,u,v,w,p,gamma,e), cell index i stored
 * at q[7*(i+1)+field], i.e. byte offset (i+1)*56 + field*8 from q.
 */

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 16
sign_mask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
    .align 8
const_half:
    .double 0.5
const_tenth:
    .double 0.1

    .text

/* CALC_C base, rho_off, p_off, g_off, dest
 * dest = sqrt( gamma * p / max(rho, tiny) )
 * tiny must already be in %xmm8.
 * Clobbers %xmm0, %xmm1, %xmm2.
 */
    .macro CALC_C base, rho_off, p_off, g_off, dest
    movsd \rho_off(\base), %xmm0
    maxsd %xmm8, %xmm0
    movsd \p_off(\base), %xmm1
    movsd \g_off(\base), %xmm2
    mulsd %xmm1, %xmm2
    divsd %xmm0, %xmm2
    sqrtsd %xmm2, \dest
    .endm

    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    /* persistent values */
    movsd   %xmm0, %xmm8            /* xmm8 = tiny */
    movsd   const_half(%rip), %xmm12
    movsd   const_tenth(%rip), %xmm13

    /* c_prev = c[-1] (cell -1 base = q+0), c_cur = c[0] (cell 0 base = q+56) */
    CALC_C  %rsi, 0, 32, 40, %xmm9
    CALC_C  %rsi, 56, 88, 96, %xmm10

    /* rax = pointer to base of "cell i-1" data; starts at cell -1 for i=0 */
    movq    %rsi, %rax
    xorq    %rcx, %rcx              /* i = 0 */

.Lloop:
    cmp     %rdi, %rcx
    jge     .Ldone

    /* c_next = c[i+1]; cell i+1 base = rax+112 */
    CALC_C  %rax, 112, 144, 152, %xmm11

    /* pmin = min(p[i-1], p[i], p[i+1]) */
    movsd   32(%rax), %xmm3          /* p[i-1] */
    movsd   88(%rax), %xmm4          /* p[i]   */
    minsd   %xmm4, %xmm3
    movsd   144(%rax), %xmm4         /* p[i+1] */
    minsd   %xmm4, %xmm3             /* xmm3 = pmin */

    /* cmin = min(c_prev, c_cur, c_next) */
    movapd  %xmm9, %xmm5
    minsd   %xmm10, %xmm5
    minsd   %xmm11, %xmm5            /* xmm5 = cmin */

    /* div = 0.5 * (u[i+1] - u[i-1]) */
    movsd   120(%rax), %xmm6         /* u[i+1] */
    movsd   8(%rax), %xmm7           /* u[i-1] */
    subsd   %xmm7, %xmm6
    mulsd   %xmm12, %xmm6            /* xmm6 = div */

    /* grad = |0.5 * (p[i+1] - p[i-1])| */
    movsd   144(%rax), %xmm0         /* p[i+1] */
    movsd   32(%rax), %xmm1          /* p[i-1] */
    subsd   %xmm1, %xmm0
    mulsd   %xmm12, %xmm0
    andpd   abs_mask(%rip), %xmm0    /* xmm0 = grad */

    /* half_pmin = 0.5 * pmin */
    mulsd   %xmm12, %xmm3

    /* cond1: grad >= half_pmin */
    comisd  %xmm3, %xmm0
    setae   %r8b

    /* negcmin = -(0.1 * cmin) */
    mulsd   %xmm13, %xmm5
    xorpd   sign_mask(%rip), %xmm5

    /* cond2: negcmin >= div */
    comisd  %xmm6, %xmm5
    setae   %r9b

    andb    %r8b, %r9b
    movzbq  %r9b, %r9
    movq    %r9, (%rdx)

    /* roll c window forward */
    movapd  %xmm10, %xmm9
    movapd  %xmm11, %xmm10

    addq    $56, %rax
    addq    $8, %rdx
    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect
