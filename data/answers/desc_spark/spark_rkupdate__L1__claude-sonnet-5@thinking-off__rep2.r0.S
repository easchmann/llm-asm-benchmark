/* spark_rkupdate - RK update of hydrodynamic state
 *
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                      double dt, double dx, double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * Args (SysV AMD64):
 *   rdi = n
 *   rsi = s0
 *   rdx = s
 *   rcx = flux
 *   xmm0 = dt
 *   xmm1 = dx
 *   xmm2 = c1
 *   xmm3 = c2
 *   xmm4 = c3
 *   xmm5 = smalldens
 *   xmm6 = smalle
 */

    .text
    .globl spark_rkupdate
    .type spark_rkupdate,@function

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Lret

    /* save callee-saved regs we need */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    /* Move scalar double args into stable xmm registers.
       We need xmm0..xmm6 as inputs but will use many xmm regs for computation,
       so spill the constants to stack. */
    subq    $64, %rsp

    /* compute negdtdx = -(dt/dx) */
    movsd   %xmm0, %xmm7      /* xmm7 = dt */
    divsd   %xmm1, %xmm7      /* xmm7 = dt/dx */
    xorpd   %xmm8, %xmm8
    subsd   %xmm7, %xmm8      /* xmm8 = -(dt/dx) */

    movsd   %xmm8, 0(%rsp)    /* negdtdx */
    movsd   %xmm2, 8(%rsp)    /* c1 */
    movsd   %xmm3, 16(%rsp)   /* c2 */
    movsd   %xmm4, 24(%rsp)   /* c3 */
    movsd   %xmm5, 32(%rsp)   /* smalldens */
    movsd   %xmm6, 40(%rsp)   /* smalle */

    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* s0 */
    movq    %rdx, %r14        /* s */
    movq    %rcx, %r15        /* flux */

    xorq    %rbx, %rbx        /* i = 0 */

.Lloop:
    /* pointers for this cell */
    leaq    (%r13,%rbx,8), %rax
    leaq    (%r13,%rax,4), %rax  /* s0 + 6*i*8 : need *48 total = 6*8 */
    /* Actually compute offset properly below instead */

    jmp     .Lcontinue

.Lcontinue:
    /* recompute addresses cleanly */
    movq    %rbx, %rax
    imulq   $48, %rax, %rax     /* 6*8 bytes per cell */
    leaq    (%r13,%rax), %r8    /* s0 + i*6*8 */
    leaq    (%r14,%rax), %r9    /* s  + i*6*8 */

    movq    %rbx, %rax
    imulq   $40, %rax, %rax     /* 5*8 bytes per face */
    leaq    (%r15,%rax), %r10   /* flux[i]   */
    leaq    40(%r10), %r11      /* flux[i+1] */

    /* load s0: rho0, vx0, vy0, vz0, E0 */
    movsd   0(%r8), %xmm0    /* rho0 */
    movsd   8(%r8), %xmm1    /* vx0 */
    movsd   16(%r8), %xmm2   /* vy0 */
    movsd   24(%r8), %xmm3  /* vz0 */
    movsd   32(%r8), %xmm4   /* E0 */

    /* load s: rho, vx, vy, vz, E */
    movsd   0(%r9), %xmm5    /* rho */
    movsd   8(%r9), %xmm6    /* vx */
    movsd   16(%r9), %xmm7   /* vy */
    movsd   24(%r9), %xmm9  /* vz */
    movsd   32(%r9), %xmm10  /* E */

    /* Build U0 components in xmm1..xmm4 (vx0..E0 become momentum/energy*rho0) */
    mulsd   %xmm0, %xmm1     /* rho0*vx0 */
    mulsd   %xmm0, %xmm2     /* rho0*vy0 */
    mulsd   %xmm0, %xmm3     /* rho0*vz0 */
    mulsd   %xmm0, %xmm4     /* rho0*E0 */
    /* xmm0 = rho0 (U0[0]) */

    /* Build Us components in xmm6..xmm10 */
    mulsd   %xmm5, %xmm6     /* rho*vx */
    mulsd   %xmm5, %xmm7     /* rho*vy */
    mulsd   %xmm5, %xmm9     /* rho*vz */
    mulsd   %xmm5, %xmm10    /* rho*E */
    /* xmm5 = rho (Us[0]) */

    /* Load flux diffs: diff[k] = flux[i+1][k] - flux[i][k], k=0..4 */
    movsd   0(%r11), %xmm11
    subsd   0(%r10), %xmm11   /* diff0 */
    movsd   8(%r11), %xmm12
    subsd   8(%r10), %xmm12   /* diff1 */
    movsd   16(%r11), %xmm13
    subsd   16(%r10), %xmm13  /* diff2 */
    movsd   24(%r11), %xmm14
    subsd   24(%r10), %xmm14  /* diff3 */
    movsd   32(%r11), %xmm15
    subsd   32(%r10), %xmm15  /* diff4 */

    /* load constants */
    movsd   0(%rsp), %xmm8    /* negdtdx */

    /* term[k] = c3 * negdtdx * diff[k]  ; multiply diff by negdtdx first */
    mulsd   %xmm8, %xmm11
    mulsd   %xmm8, %xmm12
    mulsd   %xmm8, %xmm13
    mulsd   %xmm8, %xmm14
    mulsd   %xmm8, %xmm15

    movsd   24(%rsp), %xmm8   /* c3 */
    mulsd   %xmm8, %xmm11
    mulsd   %xmm8, %xmm12
    mulsd   %xmm8, %xmm13
    mulsd   %xmm8, %xmm14
    mulsd   %xmm8, %xmm15

    /* W[k] = c1*U0[k] + c2*Us[k] + term[k] */
    movsd   8(%rsp), %xmm8    /* c1 */
    mulsd   %xmm8, %xmm0      /* c1*rho0 */
    mulsd   %xmm8, %xmm1      /* c1*rho0vx0 */
    mulsd   %xmm8, %xmm2
    mulsd   %xmm8, %xmm3
    mulsd   %xmm8, %xmm4

    movsd   16(%rsp), %xmm8   /* c2 */
    mulsd   %xmm8, %xmm5      /* c2*rho */
    mulsd   %xmm8, %xmm6
    mulsd   %xmm8, %xmm7
    mulsd   %xmm8, %xmm9
    mulsd   %xmm8, %xmm10

    addsd   %xmm5, %xmm0     /* W0 = c1*rho0 + c2*rho */
    addsd   %xmm11, %xmm0    /* + term0 */

    addsd   %xmm6, %xmm1
    addsd   %xmm12, %xmm1    /* W1 */

    addsd   %xmm7, %xmm2
    addsd   %xmm13, %xmm2    /* W2 */

    addsd   %xmm9, %xmm3
    addsd   %xmm14, %xmm3    /* W3 */

    addsd   %xmm10, %xmm4
    addsd   %xmm15, %xmm4    /* W4 */

    /* now xmm0=W0, xmm1=W1, xmm2=W2, xmm3=W3, xmm4=W4 */

    movsd   32(%rsp), %xmm8   /* smalldens */
    maxsd   %xmm8, %xmm0      /* rho' = max(W0, smalldens) */

    movsd   %xmm0, %xmm9      /* keep rho' */

    /* vx' = W1/rho' */
    divsd   %xmm0, %xmm1
    movq    %xmm9, %xmm0      /* restore rho' into xmm0 for next divides (xmm9 already same) */
    divsd   %xmm9, %xmm2
    divsd   %xmm9, %xmm3

    /* E' = max(W4/rho', smalle) */
    divsd   %xmm9, %xmm4
    movsd   40(%rsp), %xmm8   /* smalle */
    maxsd   %xmm8, %xmm4      /* E' */

    /* e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) */
    movsd   %xmm1, %xmm10
    mulsd   %xmm1, %xmm10     /* vx'^2 */
    movsd   %xmm2, %xmm11
    mulsd   %xmm2, %xmm11     /* vy'^2 */
    movsd   %xmm3, %xmm12
    mulsd   %xmm3, %xmm12     /* vz'^2 */
    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10    /* sum of squares */
    movsd   $0x3FE0000000000000, %xmm13  /* won't work: need load of 0.5 via memory */

    /* load 0.5 properly */
    mov     $0x3FE0000000000000, %rax
    movq    %rax, %xmm13
    mulsd   %xmm13, %xmm10    /* 0.5 * sumsq */

    movsd   %xmm4, %xmm14     /* E' */
    subsd   %xmm10, %xmm14    /* E' - 0.5*sumsq */
    maxsd   %xmm8, %xmm14     /* e' = max(..., smalle) */

    /* store results: rho', vx', vy', vz', E', e' */
    movsd   %xmm9, 0(%r9)
    movsd   %xmm1, 8(%r9)
    movsd   %xmm2, 16(%r9)
    movsd   %xmm3, 24(%r9)
    movsd   %xmm4, 32(%r9)
    movsd   %xmm14, 40(%r9)

    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lloop

    addq    $64, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Lret:
    ret

    .size spark_rkupdate, .-spark_rkupdate
