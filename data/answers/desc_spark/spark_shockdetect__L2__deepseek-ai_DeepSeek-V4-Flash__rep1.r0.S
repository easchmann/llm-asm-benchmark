/* spark_shockdetect.S */
    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

/* 
   void spark_shockdetect(long n, const double *q, double tiny, long *shock)
   - q: pointer to primitive state, layout per cell: [rho, u, v, w, p, gamma, e]
   - n: number of cells to process (>=1), cells indexed 0..n-1
   - tiny: tau > 0
   - shock: output array of n longs (0 or 1)
*/
spark_shockdetect:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $40, %rsp

    /* arguments:
       rdi = n
       rsi = q
       xmm0 = tiny (double)
       rdx = shock   (note: arg3 in SysV is rdx)
    */
    movq    %rdi, -8(%rbp)      /* store n */
    movq    %rsi, -16(%rbp)     /* store q pointer */
    movsd   %xmm0, -24(%rbp)    /* store tiny */
    movq    %rdx, -32(%rbp)     /* store shock pointer */

    /* Prepare constants */
    vmovsd  .LC0(%rip), %xmm13  /* 0.5 */
    vmovsd  .LC1(%rip), %xmm14  /* -0.1 */
    vmovsd  .LC2(%rip), %xmm15  /* 0.0? not used yet */

    /* Loop from i=0 to n-1 */
    movq    -8(%rbp), %r15      /* r15 = n */
    xorq    %r12, %r12          /* i = 0 */

.Lloop:
    cmpq    %r15, %r12
    jge     .Lend_loop

    /* compute indices for cells i-1, i, i+1 with guard cells */
    /* q layout: 7 doubles per cell, offset = 7*(cell+1)
       For cell index j: address q + 56*(j+1)
    */
    /* i-1 */
    movq    %r12, %rax
    subq    $1, %rax
    imulq   $56, %rax
    addq    -16(%rbp), %rax
    movaps  %rax, -40(%rbp)     /* store addr of i-1 cell */

    /* i */
    movq    %r12, %rax
    imulq   $56, %rax
    addq    -16(%rbp), %rax
    movaps  %rax, -48(%rbp)     /* store addr of i cell */

    /* i+1 */
    movq    %r12, %rax
    addq    $1, %rax
    imulq   $56, %rax
    addq    -16(%rbp), %rax
    movaps  %rax, -56(%rbp)     /* store addr of i+1 cell */

    /* load p-1, p, p+1 (pressure at index 4) */
    movq    -40(%rbp), %rax
    vmovsd  32(%rax), %xmm0     /* p_{i-1} */
    movq    -48(%rbp), %rax
    vmovsd  32(%rax), %xmm1     /* p_i */
    movq    -56(%rbp), %rax
    vmovsd  32(%rax), %xmm2     /* p_{i+1} */

    /* p_min = min(p_{i-1}, p_i, p_{i+1}) */
    vminpd  %xmm1, %xmm0, %xmm3
    vminpd  %xmm2, %xmm3, %xmm3 /* p_min */

    /* speed of sound for each: c = sqrt(gamma * p / max(rho, tiny)) */
    /* load rho and gamma for each cell */
    movq    -40(%rbp), %rax
    vmovsd  0(%rax), %xmm4      /* rho_{i-1} */
    vmovsd  40(%rax), %xmm5     /* gamma_{i-1} */
    movq    -48(%rbp), %rax
    vmovsd  0(%rax), %xmm6      /* rho_i */
    vmovsd  40(%rax), %xmm7     /* gamma_i */
    movq    -56(%rbp), %rax
    vmovsd  0(%rax), %xmm8      /* rho_{i+1} */
    vmovsd  40(%rax), %xmm9     /* gamma_{i+1} */

    /* compute max(rho,tiny) => use maxpd with tiny */
    vmovsd  -24(%rbp), %xmm10
    vmaxpd  %xmm4, %xmm10, %xmm4
    vmaxpd  %xmm6, %xmm10, %xmm6
    vmaxpd  %xmm8, %xmm10, %xmm8

    /* compute c = sqrt(gamma*p / maxrho) */
    vmulsd  %xmm5, %xmm0, %xmm0   /* gamma*p for i-1 */
    vdivsd  %xmm4, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0   /* c_{i-1} */

    vmulsd  %xmm7, %xmm1, %xmm1
    vdivsd  %xmm6, %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1   /* c_i */

    vmulsd  %xmm9, %xmm2, %xmm2
    vdivsd  %xmm8, %xmm2, %xmm2
    vsqrtsd %xmm2, %xmm2, %xmm2   /* c_{i+1} */

    /* c_min = min(c_{i-1}, c_i, c_{i+1}) */
    vminpd  %xmm1, %xmm0, %xmm1
    vminpd  %xmm2, %xmm1, %xmm1   /* c_min */

    /* load u (x-velocity, index 1) for i-1 and i+1 */
    movq    -40(%rbp), %rax
    vmovsd  8(%rax), %xmm4       /* u_{i-1} */
    movq    -56(%rbp), %rax
    vmovsd  8(%rax), %xmm5       /* u_{i+1} */

    /* D_i = 0.5 * (u_{i+1} - u_{i-1}) */
    vsubsd  %xmm4, %xmm5, %xmm6
    vmulsd  %xmm13, %xmm6, %xmm6 /* D */

    /* G_i = |0.5 * (p_{i+1} - p_{i-1})| */
    vmovsd  -40(%rbp), %rax
    vmovsd  32(%rax), %xmm7      /* p_{i-1} again */
    movq    -56(%rbp), %rax
    vmovsd  32(%rax), %xmm8      /* p_{i+1} */
    vsubsd  %xmm7, %xmm8, %xmm9
    vmulsd  %xmm13, %xmm9, %xmm9
    vandpd  .LC3(%rip), %xmm9, %xmm9 /* abs mask */

    /* Condition 1: G_i >= 0.5 * p_min */
    vmulsd  %xmm13, %xmm3, %xmm10   /* 0.5 * p_min */
    vcomisd %xmm10, %xmm9
    jb      .Lset_zero

    /* Condition 2: D_i <= -0.1 * c_min */
    vmulsd  %xmm14, %xmm1, %xmm11   /* -0.1 * c_min */
    vcomisd %xmm11, %xmm6
    ja      .Lset_zero

    /* if both true => shock = 1 */
    movq    -32(%rbp), %rax
    movq    %r12, %rcx
    movq    $1, (%rax,%rcx,8)
    jmp     .Lnext

.Lset_zero:
    movq    -32(%rbp), %rax
    movq    %r12, %rcx
    movq    $0, (%rax,%rcx,8)

.Lnext:
    incq    %r12
    jmp     .Lloop

.Lend_loop:
    addq    $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.LC0:
    .double 0.5
.LC1:
    .double -0.1
.LC2:
    .double 0.0
.LC3:
    .quad 0x7fffffffffffffff   /* abs mask for double */

    .size spark_shockdetect, .-spark_shockdetect
