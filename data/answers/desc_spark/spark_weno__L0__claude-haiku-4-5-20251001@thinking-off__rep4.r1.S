/* spark_weno x86-64 assembly implementation */

.section .rodata
.align 8
const_13_12:        .double 1.08333333333333
const_0_25:         .double 0.25
const_1_0:          .double 1.0
const_eps:          .double 1e-36
const_0_1:          .double 0.1
const_0_6:          .double 0.6
const_0_3:          .double 0.3
const_2_6:          .double 0.33333333333333
const_neg7_6:       .double -1.16666666666667
const_11_6:         .double 1.83333333333333
const_neg1_6:       .double -0.16666666666667
const_5_6:          .double 0.83333333333333
const_0:            .double 0.0

.globl spark_weno
.type spark_weno, @function

spark_weno:
    push    %rbp
    mov     %rsp, %rbp
    sub     $128, %rsp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    mov     %rdi, %r12           /* r12 = n */
    mov     %rsi, %r13           /* r13 = q */
    mov     %rdx, %r14           /* r14 = flat */
    movsd   %xmm0, -8(%rbp)       /* save smalldens */
    movsd   %xmm1, -16(%rbp)      /* save smallpres */
    mov     %rcx, %r15            /* r15 = qm */
    mov     %r8, %r10             /* r10 = qp */
    
    xor     %rbx, %rbx            /* i = 0 */

.L_i_loop:
    cmp     %rbx, %r12
    jle     .L_i_end
    
    movsd   (%r14, %rbx, 8), %xmm7  /* f = flat[i] */
    
    xor     %r9, %r9              /* v = 0 */
    
.L_v_loop:
    cmp     $7, %r9
    jge     .L_v_end
    
    /* Compute base index for Q array: i+2 cells offset */
    mov     %rbx, %rax
    add     $2, %rax              /* i + 2 (G=2) */
    imul    $56, %rax             /* (i+2)*56 = (i+2)*7*8 */
    
    /* Compute v offset */
    mov     %r9, %rcx
    imul    $8, %rcx              /* v*8 */
    
    /* Load s0 = Q(i-2, v), s1 = Q(i-1, v), s2 = Q(i, v), s3 = Q(i+1, v), s4 = Q(i+2, v) */
    mov     %rax, %rdx
    sub     $112, %rdx            /* (i-2)*7*8 */
    movsd   (%r13, %rdx, 1), %xmm0
    add     %rcx, %rdx
    movsd   -56(%r13, %rax, 1), %xmm0  /* Q(i-2, v) */
    
    mov     %rax, %rdx
    sub     $56, %rdx             /* (i-1)*7*8 */
    movsd   (%r13, %rdx, 1), %xmm1
    add     %rcx, %rdx
    movsd   -56(%r13, %rax, 1), %xmm1  /* Q(i-1, v) */
    
    movsd   (%r13, %rax, 1), %xmm2     /* Q(i, v) = Q(i+2-2, v) */
    add     %rcx, %rax
    movsd   (%r13, %rax, 1), %xmm2     /* Q(i, v) */
    
    mov     %rbx, %rax
    add     $3, %rax              /* i+3 */
    imul    $56, %rax
    mov     %r9, %rdx
    imul    $8, %rdx
    movsd   (%r13, %rax, 1), %xmm3
    add     %rdx, %rax
    movsd   (%r13, %rax, 1), %xmm3     /* Q(i+1, v) */
    
    mov     %rbx, %rax
    add     $4, %rax              /* i+4 */
    imul    $56, %rax
    mov     %r9, %rdx
    imul    $8, %rdx
    movsd   (%r13, %rax, 1), %xmm4
    add     %rdx, %rax
    movsd   (%r13, %rax, 1), %xmm4     /* Q(i+2, v) */
    
    /* Calculate b1: t = s0 - 2*s1 + s2 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    
    /* u = s0 - 4*s1 + 3*s2 */
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm10
    mulsd   const_0(%rip), %xmm10  /* Actually should be 4*s1 */
    movsd   const_0_25(%rip), %xmm10  /* Reuse */
    movsd   %xmm1, %xmm11
    movsd   %xmm11, %xmm10
    addsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm10
    subsd   %xmm10, %xmm6
    movsd   %xmm2, %xmm10
    movsd   %xmm10, %xmm11
    addsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm10
    addsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm6
    
    /* b1 = 13/12*t*t + 0.25*u*u */
    movsd   %xmm5, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   const_13_12(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    
    movsd   %xmm6, %xmm11
    mulsd   %xmm6, %xmm11
    movsd   const_0_25(%rip), %xmm12
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm10, -24(%rbp)    /* store b1 */
    
    /* b2: t = s1 - 2*s2 + s3 */
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    
    /* u = s1 - s3 */
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    
    /* b2 = 13/12*t*t + 0.25*u*u */
    movsd   %xmm5, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   const_13_12(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    
    movsd   %xmm6, %xmm11
    mulsd   %xmm6, %xmm11
    movsd   const_0_25(%rip), %xmm12
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm10, -32(%rbp)    /* store b2 */
    
    /* b3: t = s2 - 2*s3 + s4 */
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    
    /* u = 3*s2 - 4*s3 + s4 */
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm2, %xmm6
    movsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm10
    subsd   %xmm10, %xmm6
    addsd   %xmm4, %xmm6
    
    /* b3 = 13/12*t*t + 0.25*u*u */
    movsd   %xmm5, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   const_13_12(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    
    movsd   %xmm6, %xmm11
    mulsd   %xmm6, %xmm11
    movsd   const_0_25(%rip), %xmm12
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm10, -40(%rbp)    /* store b3 */
    
    /* tau = |b1 - b3| */
    movsd   -24(%rbp), %xmm5
    movsd   -40(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm10
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm5
    jge     .L_tau_positive
    xorpd   %xmm10, %xmm10
    subsd   %xmm5, %xmm10
.L_tau_positive:
    movsd   %xmm10, -48(%rbp)    /* store tau */
    
    /* Normalize b values: b = 1 + tau/(b + eps) */
    movsd   -24(%rbp), %xmm5     /* b1 */
    movsd   const_eps(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -48(%rbp), %xmm10    /* tau */
    divsd   %xmm5, %xmm10
    movsd   const_1_0(%rip), %xmm11
    addsd   %xmm10, %xmm11
    movsd   %xmm11, -24(%rbp)    /* updated b1 */
    
    movsd   -32(%rbp), %xmm5     /* b2 */
    movsd   const_eps(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -48(%rbp), %xmm10    /* tau */
    divsd   %xmm5, %xmm10
    movsd   const_1_0(%rip), %xmm11
    addsd   %xmm10, %xmm11
    movsd   %xmm11, -32(%rbp)    /* updated b2 */
    
    movsd   -40(%rbp), %xmm5     /* b3 */
    movsd   const_eps(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -48(%rbp), %xmm10    /* tau */
    divsd   %xmm5, %xmm10
    movsd   const_1_0(%rip), %xmm11
    addsd   %xmm10, %xmm11
    movsd   %xmm11, -40(%rbp)    /* updated b3 */
    
    /* Compute up: a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3 */
    movsd   -24(%rbp), %xmm5
    mulsd   const_0_1(%rip), %xmm5
    movsd   %xmm5, -56(%rbp)     /* a1 for up */
    
    movsd   -32(%rbp), %xmm5
    mulsd   const_0_6(%rip), %xmm5
    movsd   %xmm5, -64(%rbp)     /* a2 for up */
    
    movsd   -40(%rbp), %xmm5
    mulsd   const_0_3(%rip), %xmm5
    movsd   %xmm5, -72(%rbp)     /* a3 for up */
    
    movsd   -56(%rbp), %xmm5
    addsd   -64(%rbp), %xmm5
    addsd   -72(%rbp), %xmm5
    movsd   const_1_0(%rip), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -80(%rbp)     /* inv for up */
    
    /* Compute weighted sum for up */
    movsd   %xmm0, %xmm6
    mulsd   const_2_6(%rip), %xmm6
    movsd   %xmm1, %xmm10
    mulsd   const_neg7_6(%rip), %xmm10
    addsd   %xmm10, %xmm6
    movsd   %xmm2, %xmm10
    mulsd   const_11_6(%rip), %xmm10
    addsd   %xmm10, %xmm6
    mulsd   -56(%rbp), %xmm6
    movsd   %xmm6, -88(%rbp)
    
    movsd   %xmm1, %xmm6
    mulsd   const_neg1_6(%rip), %xmm6
    movsd   %xmm2, %xmm10
    mulsd   const_5_6(%rip), %xmm10
    addsd   %xmm10, %xmm6
    movsd   %xmm3, %xmm10
    mulsd   const_2_6(%rip), %xmm10
    addsd   %xmm10, %xmm6
    mulsd   -64(%rbp), %xmm6
    addsd   -88(%rbp), %xmm6
    movsd   %xmm6, -88(%rbp)
    
    movsd   %xmm2, %xmm6
    mulsd   const_2_6(%rip), %xmm6
    movsd   %xmm3, %xmm10
    mulsd   const_5_6(%rip), %xmm10
    addsd   %xmm10, %xmm6
    movsd   %xmm4, %xmm10
    mulsd   const_neg1_6(%rip), %xmm10
    addsd   %xmm10, %xmm6
    mulsd   -72(%rbp), %xmm6
    addsd   -88(%rbp), %xmm6
    
    mulsd   -80(%rbp), %xmm6     /* up before blending */
    
    /* up = f*up + (1-f)*s2 */
    movsd   %xmm7, %xmm5
    movsd   %xmm6, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   const_1_0(%rip), %xmm5
    subsd   %xmm7, %xmm5
    movsd   %xmm2, %xmm11
    mulsd   %xmm5, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm10, -88(%rbp)     /* final up */
    
    /* Compute um: a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3 */
    movsd   -24(%rbp), %xmm5
    mulsd   const_0_3(%rip), %xmm5
    movsd   %xmm5, -56(%rbp)
    
    movsd   -32(%rbp), %xmm5
    mulsd   const_0_6(%rip), %xmm5
    movsd   %xmm5, -64(%rbp)
    
    movsd   -40(%rbp), %xmm5
    mulsd   const_0_1(%rip), %xmm5
    movsd   %xmm5, -72(%rbp)
    
    movsd   -56(%rbp), %xmm5
    addsd   -64(%rbp), %xmm5
    addsd   -72(%rbp), %xmm5
    movsd   const_1_0(%rip), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -80(%rbp)     /* inv for um */
    
    /* Compute weighted sum for um */
    movsd   %xmm0, %xmm6
    mulsd   const_neg1_6(%rip), %xmm6
    movsd   %xmm1, %xmm10
    mulsd   const_5_6(%rip), %xmm10
    addsd   %xmm10, %xmm6
    movsd   %xmm2, %xmm10
    mulsd   const_2_6(%rip), %xmm10
    addsd   %xmm10, %xmm6
    mulsd   -56(%rbp), %xmm6
    movsd   %xmm6, -96(%rbp)
    
    movsd   %xmm1, %xmm6
    mulsd   const_2_6(%rip), %xmm6
    movsd   %xmm2, %xmm10
    mulsd   const_5_6(%rip), %xmm10
    addsd   %xmm10, %xmm6
    movsd   %xmm3, %xmm10
    mulsd   const_neg1_6(%rip), %xmm10
    addsd   %xmm10, %xmm6
    mulsd   -64(%rbp), %xmm6
    addsd   -96(%rbp), %xmm6
    movsd   %xmm6, -96(%rbp)
    
    movsd   %xmm2, %xmm6
    mulsd   const_11_6(%rip), %xmm6
    movsd   %xmm3, %xmm10
    mulsd   const_neg7_6(%rip), %xmm10
    addsd   %xmm10, %xmm6
    movsd   %xmm4, %xmm10
    mulsd   const_2_6(%rip), %xmm10
    addsd   %xmm10, %xmm6
    mulsd   -72(%rbp), %xmm6
    addsd   -96(%rbp), %xmm6
    
    mulsd   -80(%rbp), %xmm6     /* um before blending */
    
    /* um = f*um + (1-f)*s2 */
    movsd   %xmm7, %xmm5
    movsd   %xmm6, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   const_1_0(%rip), %xmm5
    subsd   %xmm7, %xmm5
    movsd   %xmm2, %xmm11
    mulsd   %xmm5, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm10, -96(%rbp)     /* final um */
    
    /* Check monotonicity: (up - s2) * (s2 - um) <= 0 */
    movsd   -88(%rbp), %xmm5     /* up */
    subsd   %xmm2, %xmm5         /* up - s2 */
    movsd   %xmm2, %xmm6
    movsd   -96(%rbp), %xmm10    /* um */
    subsd   %xmm10, %xmm6        /* s2 - um */
    mulsd   %xmm6, %xmm5
    
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm5
    ja      .L_no_monotonicity
    
    /* Monotonicity violated: set up = um = s2 */
    movsd   %xmm2, -88(%rbp)
    movsd   %xmm2, -96(%rbp)
    
.L_no_monotonicity:
    /* Store qp and qm */
    mov     %rbx, %rax
    imul    $56, %rax            /* i*56 = i*7*8 */
    mov     %r9, %rcx
    imul    $8, %rcx             /* v*8 */
    add     %rcx, %rax           /* offset = i*56 + v*8 */
    
    movsd   -88(%rbp), %xmm5
    movsd   %xmm5, (%r10, %rax)
    
    movsd   -96(%rbp), %xmm5
    movsd   %xmm5, (%r15, %rax)
    
    inc     %r9
    jmp     .L_v_loop
    
.L_v_end:
    /* Enforce minimum density and pressure */
    mov     %rbx, %rax
    imul    $56, %rax            /* i*56 */
    
    /* Check qp density */
    movsd   (%r10, %rax), %xmm5
    movsd   -8(%rbp), %xmm6
    comisd  %xmm6, %xmm5
    jge     .L_qp_dens_ok
    movsd   %xmm6, (%r10, %rax)
.L_qp_dens_ok:
    
    /* Check qp pressure */
    movsd   32(%r10, %rax), %xmm5
    movsd   -16(%rbp), %xmm6
    comisd  %xmm6, %xmm5
    jge     .L_qp_pres_ok
    movsd   %xmm6, 32(%r10, %rax)
.L_qp_pres_ok:
    
    /* Check qm density */
    movsd   (%r15, %rax), %xmm5
    movsd   -8(%rbp), %xmm6
    comisd  %xmm6, %xmm5
    jge     .L_qm_dens_ok
    movsd   %xmm6, (%r15, %rax)
.L_qm_dens_ok:
    
    /* Check qm pressure */
    movsd   32(%r15, %rax), %xmm5
    movsd   -16(%rbp), %xmm6
    comisd  %xmm6, %xmm5
    jge     .L_qm_pres_ok
    movsd   %xmm6, 32(%r15, %rax)
.L_qm_pres_ok:
    
    inc     %rbx
    jmp     .L_i_loop
    
.L_i_end:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    add     $128, %rsp
    pop     %rbp
    ret
