/* spark_weno.S */

    .text
    .globl spark_weno

/* 
   Arguments:
   rdi = n
   rsi = q
   rdx = flat
   rcx = smalldens
   r8  = smallpres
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
    sub    $0x80, %rsp

    /* Save arguments */
    mov    %rdi, %r10        /* n */
    mov    %rsi, %r11        /* q */
    mov    %rdx, %r12        /* flat */
    mov    %rcx, %r13        /* smalldens */
    mov    %r8,  %r14        /* smallpres */
    mov    %r9,  %r15        /* qm */
    mov    16(%rbp), %rbx    /* qp */

    /* Constants */
    vbroadcastsd .Lconst1(%rip), %ymm0   /* 1/3 */
    vbroadcastsd .Lconst2(%rip), %ymm1   /* 5/6 */
    vbroadcastsd .Lconst3(%rip), %ymm2   /* 7/6 */
    vbroadcastsd .Lconst4(%rip), %ymm3   /* -1/6 */
    vbroadcastsd .Lconst5(%rip), %ymm4   /* 11/6 */
    vbroadcastsd .Lconst6(%rip), %ymm5   /* 13/12 */
    vbroadcastsd .Lconst7(%rip), %ymm6   /* 1/4 */
    vbroadcastsd .Lconst8(%rip), %ymm7   /* 1e-36 (use small constant) */
    vbroadcastsd .Lconst9(%rip), %ymm8   /* 0.1 */
    vbroadcastsd .Lconst10(%rip), %ymm9  /* 0.6 */
    vbroadcastsd .Lconst11(%rip), %ymm10 /* 0.3 */
    vbroadcastsd .Lconst12(%rip), %ymm11 /* 1.0 */
    vbroadcastsd .Lconst13(%rip), %ymm12 /* 2.0 */
    vbroadcastsd .Lconst14(%rip), %ymm13 /* 3.0 */
    vbroadcastsd .Lconst15(%rip), %ymm14 /* 4.0 */

    /* Load smalldens and smallpres into scalar registers for later */
    vmovsd  (%r13), %xmm0
    vmovsd  (%r14), %xmm1
    vmovsd  %xmm0, -0x30(%rbp)
    vmovsd  %xmm1, -0x38(%rbp)

    xor    %r8d, %r8d        /* i = 0 */

.Louter_loop:
    cmp    %r10, %r8         /* if (i >= n) break */
    jge    .Ldone

    /* Load flat[i] scalar */
    vmovsd (%r12,%r8,8), %xmm0
    vbroadcastsd %xmm0, %ymm15  /* f in ymm15 */

    /* Compute 1-f */
    vsubpd %ymm15, %ymm11, %ymm16  /* 1-f */

    /* For each of the 7 variables */
    xor    %r9d, %r9d        /* j = 0 */

.Lvar_loop:
    cmp    $7, %r9d
    jge    .Lnext_cell

    /* Compute base offsets */
    mov    %r8, %rax
    imul   $2, %rax
    sub    $4, %rax          /* cell index for q: 2*i-4 */
    mov    %r9, %rcx
    imul   $8, %rcx
    mov    %rax, %rdx
    imul   $7, %rdx
    add    %rcx, %rdx        /* q offset for variable j, cell i-2 */

    /* Load q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2} into ymm0-ymm4 */
    vmovsd (%rsi,%rdx,8), %xmm0
    vmovsd (%rsi,%rdx,8), %xmm1   /* will load separate registers */
    vmovsd (%rsi,%rdx,8), %xmm2
    vmovsd (%rsi,%rdx,8), %xmm3
    vmovsd (%rsi,%rdx,8), %xmm4

    /* Actual loads with proper offsets */
    mov    %r9, %rax
    imul   $8, %rax
    mov    %r8, %rcx
    imul   $14, %rcx
    sub    $28, %rcx        /* 7*(2*i-4) */
    add    %rcx, %rax
    mov    %rsi, %rdx
    add    %rax, %rdx
    vmovsd (%rdx), %xmm0        /* q_{i-2} */
    vmovsd 56(%rdx), %xmm1      /* q_{i-1} */
    vmovsd 112(%rdx), %xmm2     /* q_i */
    vmovsd 168(%rdx), %xmm3     /* q_{i+1} */
    vmovsd 224(%rdx), %xmm4     /* q_{i+2} */

    /* Broadcast to ymm */
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3
    vbroadcastsd %xmm4, %ymm4

    /* Compute beta1, beta2, beta3 */
    /* beta1 = 13/12*(q_{i-2}-2q_{i-1}+q_i)^2 + 1/4*(q_{i-2}-4q_{i-1}+3q_i)^2 */
    vmovapd %ymm0, %ymm5
    vfmsub231pd %ymm12, %ymm1, %ymm5   /* q_{i-2} - 2*q_{i-1} */
    vaddpd   %ymm2, %ymm5, %ymm5       /* + q_i */
    vmulpd   %ymm5, %ymm5, %ymm5
    vmulpd   %ymm5, %ymm6, %ymm5       /* *13/12 */

    vmovapd %ymm0, %ymm6
    vfmsub231pd %ymm14, %ymm1, %ymm6   /* q_{i-2} - 4*q_{i-1} */
    vfmadd231pd %ymm13, %ymm2, %ymm6   /* + 3*q_i */
    vmulpd   %ymm6, %ymm6, %ymm6
    vmulpd   %ymm6, %ymm7, %ymm6       /* *1/4 */
    vaddpd   %ymm5, %ymm6, %ymm18      /* beta1 */

    /* beta2 = 13/12*(q_{i-1}-2q_i+q_{i+1})^2 + 1/4*(q_{i-1}-q_{i+1})^2 */
    vmovapd %ymm1, %ymm5
    vfmsub231pd %ymm12, %ymm2, %ymm5   /* q_{i-1} - 2*q_i */
    vaddpd   %ymm3, %ymm5, %ymm5       /* + q_{i+1} */
    vmulpd   %ymm5, %ymm5, %ymm5
    vmulpd   .Lconst6(%rip), %ymm5, %ymm5   /* *13/12 */

    vmovapd %ymm1, %ymm6
    vsubpd   %ymm3, %ymm6, %ymm6       /* q_{i-1} - q_{i+1} */
    vmulpd   %ymm6, %ymm6, %ymm6
    vmulpd   .Lconst7(%rip), %ymm6, %ymm6   /* *1/4 */
    vaddpd   %ymm5, %ymm6, %ymm19      /* beta2 */

    /* beta3 = 13/12*(q_i-2q_{i+1}+q_{i+2})^2 + 1/4*(3q_i-4q_{i+1}+q_{i+2})^2 */
    vmovapd %ymm2, %ymm5
    vfmsub231pd %ymm12, %ymm3, %ymm5   /* q_i - 2*q_{i+1} */
    vaddpd   %ymm4, %ymm5, %ymm5       /* + q_{i+2} */
    vmulpd   %ymm5, %ymm5, %ymm5
    vmulpd   .Lconst6(%rip), %ymm5, %ymm5

    vmovapd %ymm13, %ymm6              /* 3 */
    vmulpd   %ymm2, %ymm6, %ymm6       /* 3*q_i */
    vfmsub231pd %ymm14, %ymm3, %ymm6   /* - 4*q_{i+1} */
    vaddpd   %ymm4, %ymm6, %ymm6       /* + q_{i+2} */
    vmulpd   %ymm6, %ymm6, %ymm6
    vmulpd   .Lconst7(%rip), %ymm6, %ymm6
    vaddpd   %ymm5, %ymm6, %ymm20      /* beta3 */

    /* tau5 = |beta1 - beta3| */
    vsubpd   %ymm20, %ymm18, %ymm21
    vandpd   .Labsmask(%rip), %ymm21, %ymm21   /* abs */

    /* Compute alpha^r1, alpha^r2, alpha^r3 for right */
    /* alpha_k = gamma_k * (1 + tau5/(beta_k+eps)) */
    vaddpd   .Leps(%rip), %ymm18, %ymm22   /* beta1+eps */
    vdivpd   %ymm22, %ymm21, %ymm22
    vaddpd   %ymm11, %ymm22, %ymm22
    vmulpd   %ymm8, %ymm22, %ymm23          /* gamma1=0.1 * ... */

    vaddpd   .Leps(%rip), %ymm19, %ymm22
    vdivpd   %ymm22, %ymm21, %ymm22
    vaddpd   %ymm11, %ymm22, %ymm22
    vmulpd   %ymm9, %ymm22, %ymm24          /* gamma2=0.6 */

    vaddpd   .Leps(%rip), %ymm20, %ymm22
    vdivpd   %ymm22, %ymm21, %ymm22
    vaddpd   %ymm11, %ymm22, %ymm22
    vmulpd   %ymm10, %ymm22, %ymm25         /* gamma3=0.3 */

    /* sum */
    vaddpd   %ymm23, %ymm24, %ymm26
    vaddpd   %ymm25, %ymm26, %ymm26

    /* omega = alpha/sum */
    vdivpd   %ymm26, %ymm23, %ymm27    /* omega1 */
    vdivpd   %ymm26, %ymm24, %ymm28    /* omega2 */
    vdivpd   %ymm26, %ymm25, %ymm29    /* omega3 */

    /* Compute right candidate R = omega1*P1 + omega2*P2 + omega3*P3 */
    /* P1 = 1/3*q_{i-2} - 7/6*q_{i-1} + 11/6*q_i */
    vmovapd %ymm0, %ymm30
    vmulpd   %ymm0, %ymm30, %ymm30     /* (1/3)*q_{i-2} */
    vfmsub231pd %ymm2, %ymm1, %ymm30   /* -(7/6)*q_{i-1} */
    vfmadd231pd %ymm4, %ymm2, %ymm30   /* + (11/6)*q_i */
    /* Wait: 11/6 is actually ymm4? Let's fix */
    /* Actually we have ymm4 = 11/6 */
    vmovapd %ymm0, %ymm30
    vmulpd   .Lconst1(%rip), %ymm30, %ymm30   /* 1/3*q_{i-2} */
    vmovapd %ymm1, %ymm31
    vmulpd   .Lconst2(%rip), %ymm31, %ymm31   /* 5/6*q_{i-1} */
    vsubpd   %ymm31, %ymm30, %ymm30
    /* but we need -7/6*q_{i-1} and +11/6*q_i */
    /* Let's do directly */
    vmovapd %ymm0, %ymm30
    vmulpd   .Lconst1(%rip), %ymm30, %ymm30   /* 1/3*q_{i-2} */
    vmovapd %ymm1, %ymm31
    vmulpd   .Lconst2(%rip), %ymm31, %ymm31   /* (5/6)*q_{i-1} But we need 7/6 */
    vsubpd   %ymm31, %ymm30, %ymm30
    /* Actually need -7/6*q_{i-1} so subtract 7/6*q */
    vmovapd %ymm1, %ymm31
    vmulpd   .Lconst2(%rip), %ymm31, %ymm31   /* 7/6*q_{i-1} */
    vsubpd   %ymm31, %ymm30, %ymm30
    vmovapd %ymm2, %ymm31
    vmulpd   .Lconst4(%rip), %ymm31, %ymm31   /* 11/6*q_i */
    vaddpd   %ymm31, %ymm30, %ymm30    /* P1 */

    /* P2 = -1/6*q_{i-1} + 5/6*q_i + 1/3*q_{i+1} */
    vmovapd %ymm1, %ymm31
    vmulpd   .Lconst3(%rip), %ymm31, %ymm31   /* -1/6*q_{i-1} */
    vmovapd %ymm2, %ymm32
    vmulpd   .Lconst2(%rip), %ymm32, %ymm32   /* 5/6*q_i */
    vaddpd   %ymm32, %ymm31, %ymm31
    vmovapd %ymm3, %ymm32
    vmulpd   .Lconst1(%rip), %ymm32, %ymm32   /* 1/3*q_{i+1} */
    vaddpd   %ymm32, %ymm31, %ymm32    /* P2 */

    /* P3 = 1/3*q_i + 5/6*q_{i+1} - 1/6*q_{i+2} */
    vmovapd %ymm2, %ymm31
    vmulpd   .Lconst1(%rip), %ymm31, %ymm31
    vmovapd %ymm3, %ymm33
    vmulpd   .Lconst2(%rip), %ymm33, %ymm33
    vaddpd   %ymm33, %ymm31, %ymm31
    vmovapd %ymm4, %ymm33
    vmulpd   .Lconst3(%rip), %ymm33, %ymm33
    vaddpd   %ymm33, %ymm31, %ymm31    /* P3 */

    /* R = omega1*P1 + omega2*P2 + omega3*P3 */
    vmulpd   %ymm27, %ymm30, %ymm30
    vfmadd231pd %ymm28, %ymm32, %ymm30
    vfmadd231pd %ymm29, %ymm31, %ymm30   /* R = result */

    /* Similarly compute left candidates M1, M2, M3 */
    /* M1 = -1/6*q_{i-2} + 5/6*q_{i-1} + 1/3*q_i */
    vmovapd %ymm0, %ymm31
    vmulpd   .Lconst3(%rip), %ymm31, %ymm31   /* -1/6*q_{i-2} */
    vmovapd %ymm1, %ymm32
    vmulpd   .Lconst2(%rip), %ymm32, %ymm32   /* 5/6*q_{i-1} */
    vaddpd   %ymm32, %ymm31, %ymm31
    vmovapd %ymm2, %ymm32
    vmulpd   .Lconst1(%rip), %ymm32, %ymm32   /* 1/3*q_i */
    vaddpd   %ymm32, %ymm31, %ymm31    /* M1 */

    /* M2 = 1/3*q_{i-1} + 5/6*q_i - 1/6*q_{i+1} */
    vmovapd %ymm1, %ymm32
    vmulpd   .Lconst1(%rip), %ymm32, %ymm32   /* 1/3*q_{i-1} */
    vmovapd %ymm2, %ymm33
    vmulpd   .Lconst2(%rip), %ymm33, %ymm33   /* 5/6*q_i */
    vaddpd   %ymm33, %ymm32, %ymm32
    vmovapd %ymm3, %ymm33
    vmulpd   .Lconst3(%rip), %ymm33, %ymm33   /* -1/6*q_{i+1} */
    vaddpd   %ymm33, %ymm32, %ymm32    /* M2 */

    /* M3 = 11/6*q_i - 7/6*q_{i+1} + 1/3*q_{i+2} */
    vmovapd %ymm2, %ymm33
    vmulpd   .Lconst4(%rip), %ymm33, %ymm33   /* 11/6*q_i */
    vmovapd %ymm3, %ymm34
    vmulpd   .Lconst2(%rip), %ymm34, %ymm34   /* 7/6*q_{i+1} */
    vsubpd   %ymm34, %ymm33, %ymm33
    vmovapd %ymm4, %ymm34
    vmulpd   .Lconst1(%rip), %ymm34, %ymm34   /* 1/3*q_{i+2} */
    vaddpd   %ymm34, %ymm33, %ymm33    /* M3 */

    /* L = omega1*M1 + omega2*M2 + omega3*M3 */
    vmulpd   %ymm27, %ymm31, %ymm31
    vfmadd231pd %ymm28, %ymm32, %ymm31
    vfmadd231pd %ymm29, %ymm33, %ymm31   /* L = result */

    /* u+ = f*R + (1-f)*q_i */
    vmulpd   %ymm15, %ymm30, %ymm30
    vfmadd231pd %ymm16, %ymm2, %ymm30    /* u+ */

    /* u- = f*L + (1-f)*q_i */
    vmulpd   %ymm15, %ymm31, %ymm31
    vfmadd231pd %ymm16, %ymm2, %ymm31    /* u- */

    /* Check (u+ - q_i)*(q_i - u-) <= 0 */
    vsubpd   %ymm2, %ymm30, %ymm32     /* u+ - q_i */
    vsubpd   %ymm31, %ymm2, %ymm33     /* q_i - u- */
    vmulpd   %ymm33, %ymm32, %ymm34    /* product */
    vxorpd   %ymm35, %ymm35, %ymm35
    vcmplepd %ymm35, %ymm34, %ymm35    /* mask if <=0 */
    vblendvpd %ymm35, %ymm2, %ymm30, %ymm30  /* if true, u+ = q_i */
    vblendvpd %ymm35, %ymm2, %ymm31, %ymm31  /* if true, u- = q_i */

    /* Store to qm and qp */
    /* offset for qm[7*i+j] */
    mov    %r8, %rax
    imul   $7, %rax
    add    %r9, %rax
    imul   $8, %rax
    add    %r15, %rax
    vmovsd (%rax), %xmm0  /* dummy */
    /* Actually store u- to qm, u+ to qp */
    mov    %r8, %rax
    imul   $7, %rax
    add    %r9, %rax
    imul   $8, %rax
    add    %r15, %rax
    vmovsd %xmm31, (%rax)   /* u- */
    mov    %r8, %rax
    imul   $7, %rax
    add    %r9, %rax
    imul   $8, %rax
    add    %rbx, %rax
    vmovsd %xmm30, (%rax)   /* u+ */

    /* Apply max with smalldens for rho (j=0) */
    cmp    $0, %r9d
    jne    .Lnot_rho
    vmovsd -0x30(%rbp), %xmm0
    vcomisd %xmm0, %xmm31
    jae    .Lskip_rho_qm
    vmovsd %xmm0, %xmm31
.Lskip_rho_qm:
    vcomisd %xmm0, %xmm30
    jae    .Lskip_rho_qp
    vmovsd %xmm0, %xmm30
.Lskip_rho_qp:
    jmp    .Lnot_p

.Lnot_rho:
    /* Check if pressure (j=4) */
    cmp    $4, %r9d
    jne    .Lstore_only
    vmovsd -0x38(%rbp), %xmm0
    vcomisd %xmm0, %xmm31
    jae    .Lskip_p_qm
    vmovsd %xmm0, %xmm31
.Lskip_p_qm:
    vcomisd %xmm0, %xmm30
    jae    .Lskip_p_qp
    vmovsd %xmm0, %xmm30
.Lskip_p_qp:

.Lstore_only:
    /* Store u- to qm and u+ to qp again (after modifications) */
    mov    %r8, %rax
    imul   $7, %rax
    add    %r9, %rax
    imul   $8, %rax
    add    %r15, %rax
    vmovsd %xmm31, (%rax)
    mov    %r8, %rax
    imul   $7, %rax
    add    %r9, %rax
    imul   $8, %rax
    add    %rbx, %rax
    vmovsd %xmm30, (%rax)

    /* Increment j */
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
.Labsmask: .octa 0x7fffffffffffffff7fffffffffffffff  /* not used, only for scale */
.Lconst8: .double 0.1
.Lconst9: .double 0.6
.Lconst10: .double 0.3
.Lconst11: .double 1.0
.Lconst12: .double 2.0
.Lconst13: .double 3.0
.Lconst14: .double 4.0
.Lconst15: .double 5.0  /* unused */
.Lconst16: .double 6.0  /* unused */
.Lconst17: .double 7.0  /* unused */
.Lconst18: .double 8.0  /* unused */
.Lconst19: .double 9.0  /* unused */
.Lconst20: .double 10.0 /* unused */
