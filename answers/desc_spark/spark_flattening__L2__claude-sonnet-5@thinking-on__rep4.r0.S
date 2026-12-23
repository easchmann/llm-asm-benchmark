/* spark_flattening - x86-64 SysV, AT&T syntax */

.section .rodata
.align 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.align 8
eta:
    .double 1e-99
c85:
    .double 0.85
c10:
    .double 0.10
c75:
    .double 0.75
c50:
    .double 0.50
zero:
    .double 0.0
one:
    .double 1.0

.text

/*
 * FCOMP base
 *   base : GPR holding the address of cell j's first field (density),
 *          i.e. base = q + 56*(j+3)
 * Produces f_j in %xmm0. Uses xmm0-xmm7 as scratch, does not modify
 * the base register or any memory.
 *
 * cell layout (56 bytes/cell): 0=rho 8=vx 16=vy 24=vz 32=p 40=gamma 48=e
 */
.macro FCOMP base
    movsd  -80(\base), %xmm1      /* pm2 = p(j-2) */
    movsd  -24(\base), %xmm2      /* pm1 = p(j-1) */
    movsd   32(\base), %xmm3      /* p0  = p(j)   */
    movsd   88(\base), %xmm4      /* pp1 = p(j+1) */
    movsd  144(\base), %xmm5      /* pp2 = p(j+2) */
    movsd   40(\base), %xmm6      /* gamma0       */

    movapd %xmm4, %xmm7
    subsd  %xmm2, %xmm7
    andpd  absmask(%rip), %xmm7   /* xmm7 = dp = |pp1-pm1| */

    movapd %xmm5, %xmm0
    subsd  %xmm1, %xmm0
    andpd  absmask(%rip), %xmm0   /* denom raw */
    movsd  eta(%rip), %xmm1
    maxsd  %xmm0, %xmm1           /* xmm1 = max(eta, denom) */

    movapd %xmm7, %xmm0
    divsd  %xmm1, %xmm0           /* xmm0 = b */

    movsd  c85(%rip), %xmm2
    subsd  %xmm0, %xmm2           /* 0.85 - b */
    movsd  c10(%rip), %xmm1
    divsd  %xmm1, %xmm2           /* (0.85-b)/0.10 */
    movsd  zero(%rip), %xmm1
    maxsd  %xmm1, %xmm2
    movsd  one(%rip), %xmm1
    minsd  %xmm1, %xmm2           /* xmm2 = a */

    mulsd  %xmm3, %xmm6           /* gamma0 * p0 */
    movapd %xmm7, %xmm0
    divsd  %xmm6, %xmm0           /* xmm0 = Z */

    movsd  c75(%rip), %xmm1
    subsd  %xmm0, %xmm1           /* 0.75 - Z */
    movsd  c50(%rip), %xmm0
    divsd  %xmm0, %xmm1           /* (0.75-Z)/0.50 */
    movsd  zero(%rip), %xmm0
    maxsd  %xmm0, %xmm1
    movsd  one(%rip), %xmm0
    minsd  %xmm0, %xmm1           /* xmm1 = middle */

    maxsd  %xmm2, %xmm1           /* xmm1 = f_candidate = max(a, middle) */

    movsd  -48(\base), %xmm0      /* um1 = u(j-1) */
    movsd   64(\base), %xmm4      /* up1 = u(j+1) */
    cmpsd  $1, %xmm0, %xmm4       /* xmm4 = (up1 < um1) ? all-ones : 0 */

    movapd %xmm4, %xmm5
    andpd  %xmm4, %xmm1           /* f_candidate & mask */
    movsd  one(%rip), %xmm6
    andnpd %xmm6, %xmm5           /* (~mask) & 1.0 */
    orpd   %xmm5, %xmm1           /* final f_j */
    movapd %xmm1, %xmm0
.endm

.globl spark_flattening
.type spark_flattening,@function
spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    testq  %rdi, %rdi
    jle    .Ldone

    /* base for j = -1 : q + 56*(-1+3) = q + 112 */
    leaq   112(%rsi), %rax
    FCOMP  %rax
    movapd %xmm0, %xmm8           /* w_a = f_{-1} */

    addq   $56, %rax              /* base for j = 0 */
    FCOMP  %rax
    movapd %xmm0, %xmm9           /* w_b = f_0 */

    xorq   %r8, %r8               /* i = 0 */
.Lloop:
    addq   $56, %rax              /* base for j = i+1 */
    FCOMP  %rax
    movapd %xmm0, %xmm10          /* w_c = f_{i+1} */

    movapd %xmm8, %xmm0
    minsd  %xmm9, %xmm0
    minsd  %xmm10, %xmm0
    movsd  %xmm0, (%rdx,%r8,8)

    movapd %xmm9, %xmm8
    movapd %xmm10, %xmm9

    incq   %r8
    cmpq   %rdi, %r8
    jl     .Lloop

.Ldone:
    ret
.size spark_flattening, .-spark_flattening
