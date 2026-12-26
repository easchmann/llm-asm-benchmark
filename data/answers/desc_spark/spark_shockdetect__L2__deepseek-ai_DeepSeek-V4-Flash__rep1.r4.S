    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    /* arguments:
       rdi = n
       rsi = q
       xmm0 = tiny (double)
       rcx = shock
    */
    
    /* Prepare constants */
    vmovsd  .LC0(%rip), %xmm13  /* 0.5 */
    vmovsd  .LC1(%rip), %xmm14  /* -0.1 */
    vmovsd  .LC2(%rip), %xmm15  /* abs mask */
    
    /* Save tiny */
    vmovsd  %xmm0, -8(%rsp)
    
    /* Loop from i=0 to n-1 */
    xorq    %r12, %r12          /* i = 0 */
    movq    %rdi, %r15          /* r15 = n */
    movq    %rsi, %rbx          /* rbx = q */
    movq    %rcx, %r14          /* r14 = shock */

.Lloop:
    cmpq    %r15, %r12
    jge     .Lend_loop

    /* compute addresses for cells i-1, i, i+1 */
    /* q layout: 7 doubles per cell, offset = 56*(cell+1) */
    
    /* Address for cell i-1: q + 56*(i) */
    movq    %r12, %rax
    imulq   $56, %rax
    addq    %rbx, %rax
    movq    %rax, %r13          /* r13 = addr of i-1 cell */
    
    /* Address for cell i: q + 56*(i+1) */
    movq    %r12, %rax
    incq    %rax
    imulq   $56, %rax
    addq    %rbx, %rax
    movq    %rax, %r10          /* r10 = addr of i cell */
    
    /* Address for cell i+1: q + 56*(i+2) */
    movq    %r12, %rax
    addq    $2, %rax
    imulq   $56, %rax
    addq    %rbx, %rax
    movq    %rax, %r11          /* r11 = addr of i+1 cell */
    
    /* load p-1, p, p+1 (pressure at offset 4*8=32) */
    vmovsd  32(%r13), %xmm0     /* p_{i-1} */
    vmovsd  32(%r10), %xmm1     /* p_i */
    vmovsd  32(%r11), %xmm2     /* p_{i+1} */
    
    /* p_min = min(p_{i-1}, p_i, p_{i+1}) */
    vminsd  %xmm1, %xmm0, %xmm3
    vminsd  %xmm2, %xmm3, %xmm3 /* p_min */
    
    /* load rho and gamma for each cell */
    vmovsd  0(%r13), %xmm4      /* rho_{i-1} */
    vmovsd  40(%r13), %xmm5     /* gamma_{i-1} */
    vmovsd  0(%r10), %xmm6      /* rho_i */
    vmovsd  40(%r10), %xmm7     /* gamma_i */
    vmovsd  0(%r11), %xmm8      /* rho_{i+1} */
    vmovsd  40(%r11), %xmm9     /* gamma_{i+1} */
    
    /* load tiny */
    vmovsd  -8(%rsp), %xmm10
    
    /* compute max(rho,tiny) using scalar max */
    vmaxsd  %xmm4, %xmm10, %xmm4
    vmaxsd  %xmm6, %xmm10, %xmm6
    vmaxsd  %xmm8, %xmm10, %xmm8
    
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
    vminsd  %xmm1, %xmm0, %xmm1
    vminsd  %xmm2, %xmm1, %xmm1   /* c_min */
    
    /* load u (x-velocity, index 1) for i-1 and i+1 */
    vmovsd  8(%r13), %xmm4       /* u_{i-1} */
    vmovsd  8(%r11), %xmm5       /* u_{i+1} */
    
    /* D_i = 0.5 * (u_{i+1} - u_{i-1}) */
    vsubsd  %xmm4, %xmm5, %xmm6
    vmulsd  %xmm13, %xmm6, %xmm6 /* D */
    
    /* G_i = |0.5 * (p_{i+1} - p_{i-1})| */
    vmovsd  32(%r13), %xmm7      /* p_{i-1} */
    vmovsd  32(%r11), %xmm8      /* p_{i+1} */
    vsubsd  %xmm7, %xmm8, %xmm9
    vmulsd  %xmm13, %xmm9, %xmm9
    vpand   %xmm15, %xmm9, %xmm9 /* abs mask */
    
    /* Condition 1: G_i >= 0.5 * p_min */
    vmulsd  %xmm13, %xmm3, %xmm10   /* 0.5 * p_min */
    vcomisd %xmm10, %xmm9
    jb      .Lset_zero
    
    /* Condition 2: D_i <= -0.1 * c_min */
    vmulsd  %xmm14, %xmm1, %xmm11   /* -0.1 * c_min */
    vcomisd %xmm11, %xmm6
    ja      .Lset_zero
    
    /* if both true => shock = 1 */
    movq    $1, (%r14,%r12,8)
    jmp     .Lnext
    
.Lset_zero:
    movq    $0, (%r14,%r12,8)
    
.Lnext:
    incq    %r12
    jmp     .Lloop
    
.Lend_loop:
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
    .quad 0x7fffffffffffffff   /* abs mask for double */
