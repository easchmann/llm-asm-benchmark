/* spark_weno.S */
    .text
    .globl spark_weno

/*
   Arguments:
   rdi = n
   rsi = q
   rdx = flat
   rcx = smalldens (pointer to double)
   r8  = smallpres (pointer to double)
   r9  = qm
   stack[0] = qp
*/

spark_weno:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $0x40, %rsp

    /* Save arguments */
    mov    %rdi, %r10        /* n */
    mov    %rsi, %r11        /* q */
    mov    %rdx, %r12        /* flat */
    mov    %rcx, %r13        /* smalldens */
    mov    %r8,  %r14        /* smallpres */
    mov    %r9,  %r15        /* qm */
    mov    16(%rbp), %rbx    /* qp */

    /* Load smalldens and smallpres into xmm14, xmm15 */
    vmovsd (%r13), %xmm14
    vmovsd (%r14), %xmm15

    /* Load constants into ymm0-ymm13 */
    vbroadcastsd .Lconst1(%rip), %ymm0   /* 1/3 */
    vbroadcastsd .Lconst2(%rip), %ymm1   /* 5/6 */
    vbroadcastsd .Lconst3(%rip), %ymm2   /* -1/6 */
    vbroadcastsd .Lconst4(%rip), %ymm3   /* 11/6 */
    vbroadcastsd .Lconst5(%rip), %ymm4   /* 7/6 */
    vbroadcastsd .Lconst6(%rip), %ymm5   /* 13/12 */
    vbroadcastsd .Lconst7(%rip), %ymm6   /* 1/4 */
    vbroadcastsd .Leps(%rip), %ymm7      /* 1e-36 */
    vbroadcastsd .Lconst8(%rip), %ymm8   /* 0.1 */
    vbroadcastsd .Lconst9(%rip), %ymm9   /* 0.6 */
    vbroadcastsd .Lconst10(%rip), %ymm10 /* 0.3 */
    vbroadcastsd .Lconst11(%rip), %ymm11 /* 1.0 */
    vbroadcastsd .Lconst12(%rip), %ymm12 /* 2.0 */
    vbroadcastsd .Lconst13(%rip), %ymm13 /* 3.0 */
    /* ymm14-ymm15 also available */

    xor    %r8d, %r8d        /* i = 0 */

.Louter_loop:
    cmp    %r10, %r8         /* if (i >= n) break */
    jge    .Ldone

    /* Load flat[i] and compute 1-f */
    vmovsd (%r12,%r8,8), %xmm0
    vbroadcastsd %xmm0, %ymm14   /* f in ymm14 */
    vsubpd %ymm14, %ymm11, %ymm15 /* 1-f in ymm15 */

    /* For each of 7 variables */
    xor    %r9d, %r9d        /* j = 0 */

.Lvar_loop:
    cmp    $7, %r9d
    jge    .Lnext_cell

    /* Compute base offset for q: 7*(2*i-4+j) * 8 bytes */
    mov    %r8, %rax
    imul   $14, %rax
    sub    $28, %rax
    add    %r9, %rax
    imul   $8, %rax
    add    %r11, %rax        /* points to q_{i-2} for var j */

    /* Load q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2} */
    vmovsd (%rax), %xmm0
    vmovsd 56(%rax), %xmm1
    vmovsd 112(%rax), %xmm2
    vmovsd 168(%rax), %xmm3
    vmovsd 224(%rax), %xmm4

    /* Broadcast to ymm */
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3
    vbroadcastsd %xmm4, %ymm4

    /* Compute beta1 = 13/12*(q0-2q1+q2)^2 + 1/4*(q0-4q1+3q2)^2 */
    vmovapd %ymm0, %ymm5
    vfmsub231pd %ymm12, %ymm1, %ymm5   /* q0 - 2*q1 */
    vaddpd   %ymm2, %ymm5, %ymm5       /* + q2 */
    vmulpd   %ymm5, %ymm5, %ymm5
    vmulpd   %ymm5, %ymm6, %ymm5       /* *13/12 */

    vmovapd %ymm0, %ymm6
    vfmsub231pd %ymm13, %ymm1, %ymm6   /* q0 - 3*q1 */
    vsubpd   %ymm1, %ymm6, %ymm6       /* q0 - 4*q1 */
    vfmadd231pd %ymm12, %ymm2, %ymm6   /* + 2*q2? No: + (3*q2) */
    /* Need 3*q2, use ymm13 */
    vmovapd %ymm0, %ymm6
    vfmsub231pd %ymm13, %ymm1, %ymm6   /* q0 - 3*q1 */
    vsubpd   %ymm1, %ymm6, %ymm6       /* q0 - 4*q1 */
    vmovapd %ymm2, %ymm0               /* save q2 in ymm0? No, keep 0 */
    vmovapd %ymm2, %ymm13              /* save q2 in ymm13 (but 13 is const 3) - conflict */
    /* restore ymm13 */
    vbroadcastsd .Lconst13(%rip), %ymm13
    /* Do properly */
    vmovapd %ymm2, %ymm6               /* q2 */
    vfmsub231pd %ymm13, %ymm2, %ymm6   /* q2 - 3*q2 = -2*q2 wrong */

    /* Better: compute (q0 - 4*q1 + 3*q2) using registers */
    vmovapd %ymm0, %ymm6
    vmovapd %ymm1, %ymm0                /* temp */
    vmulpd  %ymm13, %ymm2, %ymm7        /* 3*q2 */
    vmovapd %ymm0, %ymm1                /* restore q1 */
    vmovapd %ymm0, %ymm0                /* q0 */
    vmulpd  %ymm13, %ymm2, %ymm7        /* 3*q2 */
    vmovapd %ymm0, %ymm5
    vfmsub231pd %ymm13, %ymm1, %ymm5   /* q0 - 3*q1 */
    vsubpd   %ymm1, %ymm5, %ymm5       /* q0 - 4*q1 */
    vaddpd   %ymm7, %ymm5, %ymm5       /* + 3*q2 */
    vmulpd   %ymm5, %ymm5, %ymm5
    vmulpd   %ymm5, %ymm6, %ymm5       /* *1/4 */
    vaddpd   %ymm5, %ymm0, %ymm18      /* beta1 */  /* ymm0 currently q0? need fix */

    /* Simplify: use explicit calculations */
    /* beta1 = 13/12*(q0-2q1+q2)^2 + 1/4*(q0-4q1+3q2)^2 */
    vmovapd %ymm0, %ymm5
    vsubpd   %ymm1, %ymm5, %ymm5
    vsubpd   %ymm1, %ymm5, %ymm5       /* q0-2q1 */
    vaddpd   %ymm2, %ymm5, %ymm5       /* +q2 */
    vmulpd   %ymm5, %ymm5, %ymm5
    vmulpd   %ymm5, %ymm6, %ymm5       /* *13/12 */

    vmovapd %ymm0, %ymm6
    vmulpd   %ymm13, %ymm2, %ymm7      /* 3*q2 */
    vmulpd   %ymm13, %ymm1, %ymm8      /* 3*q1 (temp) */
    vsubpd   %ymm8, %ymm6, %ymm6       /* q0-3q1 */
    vsubpd   %ymm1, %ymm6, %ymm6       /* q0-4q1 */
    vaddpd   %ymm7, %ymm6, %ymm6       /* +3q2 */
    vmulpd   %ymm6, %ymm6, %ymm6
    vmulpd   %ymm6, %ymm7, %ymm6       /* *1/4 (ymm7 is 3*q2 but used as scalar 1/4? no) */
    /* Fix: restore constants */
    vbroadcastsd .Lconst7(%rip), %ymm7   /* 1/4 */
    vmulpd   %ymm6, %ymm7, %ymm6
    vaddpd   %ymm5, %ymm6, %ymm18      /* beta1 */

    /* beta2 = 13/12*(q1-2q2+q3)^2 + 1/4*(q1-q3)^2 */
    vmovapd %ymm1, %ymm5
    vsubpd   %ymm2, %ymm5, %ymm5
    vsubpd   %ymm2, %ymm5, %ymm5       /* q1-2q2 */
    vaddpd   %ymm3, %ymm5, %ymm5       /* +q3 */
    vmulpd   %ymm5, %ymm5, %ymm5
    vbroadcastsd .Lconst6(%rip), %ymm6  /* 13/12 */
    vmulpd   %ymm5, %ymm6, %ymm5

    vmovapd %ymm1, %ymm6
    vsubpd   %ymm3, %ymm6, %ymm6       /* q1-q3 */
    vmulpd   %ymm6, %ymm6, %ymm6
    vbroadcastsd .Lconst7(%rip), %ymm7  /* 1/4 */
    vmulpd   %ymm6, %ymm7, %ymm6
    vaddpd   %ymm5, %ymm6, %ymm19      /* beta2 */

    /* beta3 = 13/12*(q2-2q3+q4)^2 + 1/4*(3q2-4q3+q4)^2 */
    vmovapd %ymm2, %ymm5
    vsubpd   %ymm3, %ymm5, %ymm5
    vsubpd   %ymm3, %ymm5, %ymm5       /* q2-2q3 */
    vaddpd   %ymm4, %ymm5, %ymm5       /* +q4 */
    vmulpd   %ymm5, %ymm5, %ymm5
    vbroadcastsd .Lconst6(%rip), %ymm6  /* 13/12 */
    vmulpd   %ymm5, %ymm6, %ymm5

    vmovapd %ymm2, %ymm6
    vmovapd %ymm3, %ymm7
    vbroadcastsd .Lconst13(%rip), %ymm8  /* 3 */
    vmulpd   %ymm8, %ymm6, %ymm6        /* 3*q2 */
    vbroadcastsd .Lconst14(%rip), %ymm8  /* 4 */
    vmulpd   %ymm8, %ymm7, %ymm7        /* 4*q3 */
    vsubpd   %ymm7, %ymm6, %ymm6        /* 3q2-4q3 */
    vaddpd   %ymm4, %ymm6, %ymm6        /* +q4 */
    vmulpd   %ymm6, %ymm6, %ymm6
    vbroadcastsd .Lconst7(%rip), %ymm7  /* 1/4 */
    vmulpd   %ymm6, %ymm7, %ymm6
    vaddpd   %ymm5, %ymm6, %ymm20       /* beta3 */

    /* tau5 = |beta1 - beta3| */
    vsubpd   %ymm20, %ymm18, %ymm21
    vandpd   .Labsmask(%rip), %ymm21, %ymm21

    /* Compute alpha for right: alpha_k = gamma_k * (1 + tau5/(beta_k+eps)) */
    /* Right gamma: (0.1, 0.6, 0.3) */
    vbroadcastsd .Lconst8(%rip), %ymm8   /* 0.1 */
    vbroadcastsd .Lconst9(%rip), %ymm9   /* 0.6 */
    vbroadcastsd .Lconst10(%rip), %ymm10 /* 0.3 */

    vaddpd   %ymm18, %ymm7, %ymm22       /* beta1+eps (ymm7=1e-36) */
    vdivpd   %ymm22, %ymm21, %ymm22
    vaddpd   %ymm11, %ymm22, %ymm22      /* +1 */
    vmulpd   %ymm8, %ymm22, %ymm23       /* alpha1 */

    vaddpd   %ymm19, %ymm7, %ymm22
    vdivpd   %ymm22, %ymm21, %ymm22
    vaddpd   %ymm11, %ymm22, %ymm22
    vmulpd   %ymm9, %ymm22, %ymm24       /* alpha2 */

    vaddpd   %ymm20, %ymm7, %ymm22
    vdivpd   %ymm22, %ymm21, %ymm22
    vaddpd   %ymm11, %ymm22, %ymm22
    vmulpd   %ymm10, %ymm22, %ymm25      /* alpha3 */

    vaddpd   %ymm23, %ymm24, %ymm26
    vaddpd   %ymm25, %ymm26, %ymm26      /* sum */

    vdivpd   %ymm26, %ymm23, %ymm27      /* omega1 */
    vdivpd   %ymm26, %ymm24, %ymm28      /* omega2 */
    vdivpd   %ymm26, %ymm25, %ymm29      /* omega3 */

    /* Compute P1,P2,P3 for right face */
    /* P1 = 1/3*q0 - 7/6*q1 + 11/6*q2 */
    vmovapd %ymm0, %ymm30
    vbroadcastsd .Lconst1(%rip), %ymm0   /* 1/3 (but we need q0) -> save q0 elsewhere */
    /* use q0 in ymm0 originally, but now overwritten - need to reload */
    /* Reload q values - store them in memory first */
    /* Better to recompute q values from original pointer */
    /* Since we have pointer in rax, reload */
    /* We'll just reload from memory */
    mov    %rax, %rcx
    vmovsd (%rcx), %xmm0
    vmovsd 56(%rcx), %xmm1
    vmovsd 112(%rcx), %xmm2
    vmovsd 168(%rcx), %xmm3
    vmovsd 224(%rcx), %xmm4
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3
    vbroadcastsd %xmm4, %ymm4

    /* Now compute P1 */
    vmovapd %ymm0, %ymm30
    vbroadcastsd .Lconst1(%rip), %ymm0  /* 1/3 */
    vmulpd   %ymm0, %ymm30, %ymm30      /* 1/3*q0 */
    vbroadcastsd .Lconst5(%rip), %ymm0  /* 7/6 */
    vmulpd   %ymm0, %ymm1, %ymm31
    vsubpd   %ymm31, %ymm30, %ymm30     /* -7/6*q1 */
    vbroadcastsd .Lconst4(%rip), %ymm0  /* 11/6 */
    vmulpd   %ymm0, %ymm2, %ymm31
    vaddpd   %ymm31, %ymm30, %ymm30     /* P1 */

    /* P2 = -1/6*q1 + 5/6*q2 + 1/3*q3 */
    vbroadcastsd .Lconst3(%rip), %ymm0  /* -1/6 */
    vmulpd   %ymm0, %ymm1, %ymm31
    vbroadcastsd .Lconst2(%rip), %ymm0  /* 5/6 */
    vmulpd   %ymm0, %ymm2, %ymm32
    vaddpd   %ymm32, %ymm31, %ymm31
    vbroadcastsd .Lconst1(%rip), %ymm0  /* 1/3 */
    vmulpd   %ymm0, %ymm3, %ymm32
    vaddpd   %ymm32, %ymm31, %ymm31     /* P2 */

    /* P3 = 1/3*q2 + 5/6*q3 - 1/6*q4 */
    vbroadcastsd .Lconst1(%rip), %ymm0  /* 1/3 */
    vmulpd   %ymm0, %ymm2, %ymm32
    vbroadcastsd .Lconst2(%rip), %ymm0  /* 5/6 */
    vmulpd   %ymm0, %ymm3, %ymm33
    vaddpd   %ymm33, %ymm32, %ymm32
    vbroadcastsd .Lconst3(%rip), %ymm0  /* -1/6 */
    vmulpd   %ymm0, %ymm4, %ymm33
    vaddpd   %ymm33, %ymm32, %ymm32     /* P3 */

    /* R = omega1*P1 + omega2*P2 + omega3*P3 */
    vmulpd   %ymm27, %ymm30, %ymm30
    vfmadd231pd %ymm28, %ymm31, %ymm30
    vfmadd231pd %ymm29, %ymm32, %ymm30  /* R */

    /* Compute M1,M2,M3 for left face */
    /* M1 = -1/6*q0 + 5/6*q1 + 1/3*q2 */
    vbroadcastsd .Lconst3(%rip), %ymm0 /* -1/6 */
    vmulpd   %ymm0, %ymm0, %ymm31      /* -1/6*q0? No, use q0 */
    vmulpd   %ymm0, %ymm0, %ymm31      /* wrong */
    /* Correct: */
    vbroadcastsd .Lconst3(%rip), %ymm0 /* -1/6 */
    vmulpd   %ymm0, %ymm0, %ymm31      /* -1/6 * q0 */
    /* No, need q0, use register */
    vbroadcastsd .Lconst3(%rip), %ymm0 
    vmulpd   %ymm0, %ymm0, %ymm31      /* -1/6 * q0 (q0 in ymm0) */
    /* q0 is in ymm0 currently 1/3 constant - reload q0 */
    /* Instead use memory reload */
    mov    %rax, %rcx
    vmovsd (%rcx), %xmm0
    vmovsd 56(%rcx), %xmm1
    vmovsd 112(%rcx), %xmm2
    vmovsd 168(%rcx), %xmm3
    vmovsd 224(%rcx), %xmm4
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3
    vbroadcastsd %xmm4, %ymm4

    vbroadcastsd .Lconst3(%rip), %ymm5 /* -1/6 */
    vmulpd   %ymm5, %ymm0, %ymm31
    vbroadcastsd .Lconst2(%rip), %ymm5 /* 5/6 */
    vmulpd   %ymm5, %ymm1, %ymm32
    vaddpd   %ymm32, %ymm31, %ymm31
    vbroadcastsd .Lconst1(%rip), %ymm5 /* 1/3 */
    vmulpd   %ymm5, %ymm2, %ymm32
    vaddpd   %ymm32, %ymm31, %ymm31   /* M1 */

    /* M2 = 1/3*q1 + 5/6*q2 - 1/6*q3 */
    vbroadcastsd .Lconst1(%rip), %ymm5
    vmulpd   %ymm5, %ymm1, %ymm32
    vbroadcastsd .Lconst2(%rip), %ymm5
    vmulpd   %ymm5, %ymm2, %ymm33
    vaddpd   %ymm33, %ymm32, %ymm32
    vbroadcastsd .Lconst3(%rip), %ymm5
    vmulpd   %ymm5, %ymm3, %ymm33
    vaddpd   %ymm33, %ymm32, %ymm32   /* M2 */

    /* M3 = 11/6*q2 - 7/6*q3 + 1/3*q4 */
    vbroadcastsd .Lconst4(%rip), %ymm5
    vmulpd   %ymm5, %ymm2, %ymm33
    vbroadcastsd .Lconst5(%rip), %ymm5
    vmulpd   %ymm5, %ymm3, %ymm34
    vsubpd   %ymm34, %ymm33, %ymm33
    vbroadcastsd .Lconst1(%rip), %ymm5
    vmulpd   %ymm5, %ymm4, %ymm34
    vaddpd   %ymm34, %ymm33, %ymm33   /* M3 */

    /* L = omega1*M1 + omega2*M2 + omega3*M3 */
    vmulpd   %ymm27, %ymm31, %ymm31
    vfmadd231pd %ymm28, %ymm32, %ymm31
    vfmadd231pd %ymm29, %ymm33, %ymm31  /* L */

    /* u+ = f*R + (1-f)*q2 */
    vmulpd   %ymm14, %ymm30, %ymm30
    vfmadd231pd %ymm15, %ymm2, %ymm30   /* u+ */

    /* u- = f*L + (1-f)*q2 */
    vmulpd   %ymm14, %ymm31, %ymm31
    vfmadd231pd %ymm15, %ymm2, %ymm31   /* u- */

    /* Check (u+ - q2)*(q2 - u-) <= 0 */
    vsubpd   %ymm2, %ymm30, %ymm32
    vsubpd   %ymm31, %ymm2, %ymm33
    vmulpd   %ymm33, %ymm32, %ymm34
    vxorpd   %ymm35, %ymm35, %ymm35
    vcmplepd %ymm35, %ymm34, %ymm35
    vblendvpd %ymm35, %ymm2, %ymm30, %ymm30
    vblendvpd %ymm35, %ymm2, %ymm31, %ymm31

    /* Apply max: rho (j=0) and p (j=4) */
    cmp    $0, %r9d
    jne    .Lnot_rho
    /* rho max with smalldens (xmm14) */
    vcomisd %xmm14, %xmm31
    jae    .Lskip_rho_qm
    vmovsd %xmm14, %xmm31
.Lskip_rho_qm:
    vcomisd %xmm14, %xmm30
    jae    .Lskip_rho_qp
    vmovsd %xmm14, %xmm30
.Lskip_rho_qp:
    jmp    .Lstore

.Lnot_rho:
    cmp    $4, %r9d
    jne    .Lstore
    /* p max with smallpres (xmm15) */
    vcomisd %xmm15, %xmm31
    jae    .Lskip_p_qm
    vmovsd %xmm15, %xmm31
.Lskip_p_qm:
    vcomisd %xmm15, %xmm30
    jae    .Lskip_p_qp
    vmovsd %xmm15, %xmm30
.Lskip_p_qp:

.Lstore:
    /* Store to qm and qp */
    mov    %r8, %rax
    imul   $7, %rax
    add    %r9, %rax
    imul   $8, %rax
    add    %r15, %rax
    vmovsd %xmm31, (%rax)    /* u- into qm */

    mov    %r8, %rax
    imul   $7, %rax
    add    %r9, %rax
    imul   $8, %rax
    add    %rbx, %rax
    vmovsd %xmm30, (%rax)    /* u+ into qp */

    inc    %r9d
    jmp    .Lvar_loop

.Lnext_cell:
    inc    %r8d
    jmp    .Louter_loop

.Ldone:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.section .rodata
.align 32
.Lconst1: .double 0.3333333333333333   /* 1/3 */
.Lconst2: .double 0.8333333333333334   /* 5/6 */
.Lconst3: .double -0.16666666666666666 /* -1/6 */
.Lconst4: .double 1.8333333333333333   /* 11/6 */
.Lconst5: .double 1.1666666666666667   /* 7/6 */
.Lconst6: .double 1.0833333333333333   /* 13/12 */
.Lconst7: .double 0.25                /* 1/4 */
.Leps:    .double 1e-36
.Labsmask: .octa 0x7fffffffffffffff7fffffffffffffff  /* abs mask for 2 doubles */
.Lconst8: .double 0.1
.Lconst9: .double 0.6
.Lconst10: .double 0.3
.Lconst11: .double 1.0
.Lconst12: .double 2.0
.Lconst13: .double 3.0
.Lconst14: .double 4.0
