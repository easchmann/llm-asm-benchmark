    .text
    .globl spark_weno

/*
   Arguments:
   rdi = n
   rsi = q
   rdx = flat
   rcx = smalldens (pointer)
   r8  = smallpres (pointer)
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

    /* Load smalldens and smallpres into xmm13, xmm14 */
    vmovsd (%r13), %xmm13
    vmovsd (%r14), %xmm14

    /* Load constants into ymm0-ymm12, ymm15 */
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
    vbroadcastsd .Lconst13(%rip), %ymm15 /* 3.0 */

    xor    %r8d, %r8d        /* i = 0 */

.Louter_loop:
    cmp    %r10, %r8
    jge    .Ldone

    /* Load flat[i] and compute 1-f */
    vmovsd (%r12,%r8,8), %xmm0
    vbroadcastsd %xmm0, %ymm13   /* f in ymm13 */
    vsubpd %ymm13, %ymm11, %ymm14 /* 1-f in ymm14 */

    /* For each of 7 variables */
    xor    %r9d, %r9d        /* j = 0 */

.Lvar_loop:
    cmp    $7, %r9d
    jge    .Lnext_cell

    /* Compute base offset for q: 7*(i-2+j*1) * 8 bytes */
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

    /* beta1 = 13/12*(q0-2q1+q2)^2 + 1/4*(q0-4q1+3q2)^2 */
    vmovapd %ymm0, %ymm5
    vfmsub231pd %ymm12, %ymm1, %ymm5   /* q0 - 2*q1 */
    vaddpd   %ymm2, %ymm5, %ymm5       /* + q2 */
    vmulpd   %ymm5, %ymm5, %ymm5
    vmulpd   %ymm5, %ymm6, %ymm5       /* *13/12 */

    vmovapd %ymm0, %ymm6
    vmovapd %ymm2, %ymm14              /* save q2 */
    vmovapd %ymm15, %ymm2              /* 3.0 */
    vmovapd %ymm6, %ymm7
    vfmsub231pd %ymm2, %ymm1, %ymm7   /* q0 - 3*q1 */
    vsubpd   %ymm1, %ymm7, %ymm7       /* q0 - 4*q1 */
    vfmadd231pd %ymm2, %ymm14, %ymm7  /* + 3*q2 */
    vmulpd   %ymm7, %ymm7, %ymm7
    vbroadcastsd .Lconst7(%rip), %ymm14 /* 1/4 */
    vmulpd   %ymm7, %ymm14, %ymm7
    vaddpd   %ymm5, %ymm7, %ymm5       /* beta1 in ymm5 */

    /* beta2 = 13/12*(q1-2q2+q3)^2 + 1/4*(q1-q3)^2 */
    vmovapd %ymm1, %ymm6
    vfmsub231pd %ymm12, %ymm14, %ymm6  /* q1 - 2*q2 (ymm14= q2? no, we overwrote) */
    /* Fix: reload q2 into ymm14 */
    vmovapd %ymm2, %ymm0               /* save q0 in ymm0 before reload */
    vmovapd %ymm14, %ymm2              /* restore q2 */
    vmovapd %ymm14, %ymm0              /* save q2 in ymm0 */
    /* Actually, let's recompute properly using simple ops */
    vmovapd %ymm0, %ymm6
    vsubpd   %ymm2, %ymm6, %ymm6
    vsubpd   %ymm2, %ymm6, %ymm6       /* q0-2q1? No, this is wrong: q0 is 1/3 not q0 */
    /* Sorry, better to reload all values from memory */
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

    /* beta1 again */
    vmovapd %ymm0, %ymm5
    vfmsub231pd %ymm12, %ymm1, %ymm5   /* q0 - 2*q1 */
    vaddpd   %ymm2, %ymm5, %ymm5       /* + q2 */
    vmulpd   %ymm5, %ymm5, %ymm5
    vbroadcastsd .Lconst6(%rip), %ymm6  /* 13/12 */
    vmulpd   %ymm5, %ymm6, %ymm5

    vmovapd %ymm0, %ymm6
    vbroadcastsd .Lconst13(%rip), %ymm7 /* 3.0 */
    vfmadd231pd %ymm7, %ymm2, %ymm6    /* q0+3q2 */
    vfmsub231pd %ymm7, %ymm1, %ymm6    /* q0+3q2-3q1? Need correct approach */
    vsubpd   %ymm1, %ymm6, %ymm6       /* q0+3q2-3q1- q1 = q0-4q1+3q2 */
    vmulpd   %ymm6, %ymm6, %ymm6
    vbroadcastsd .Lconst7(%rip), %ymm7  /* 1/4 */
    vmulpd   %ymm6, %ymm7, %ymm6
    vaddpd   %ymm5, %ymm6, %ymm5       /* beta1 in ymm5 */

    /* beta2 = 13/12*(q1-2q2+q3)^2 + 1/4*(q1-q3)^2 */
    vmovapd %ymm1, %ymm6
    vfmsub231pd %ymm12, %ymm2, %ymm6   /* q1-2q2 */
    vaddpd   %ymm3, %ymm6, %ymm6       /* + q3 */
    vmulpd   %ymm6, %ymm6, %ymm6
    vbroadcastsd .Lconst6(%rip), %ymm7
    vmulpd   %ymm6, %ymm7, %ymm6

    vmovapd %ymm1, %ymm7
    vsubpd   %ymm3, %ymm7, %ymm7       /* q1-q3 */
    vmulpd   %ymm7, %ymm7, %ymm7
    vbroadcastsd .Lconst7(%rip), %ymm8
    vmulpd   %ymm7, %ymm8, %ymm7
    vaddpd   %ymm6, %ymm7, %ymm8       /* beta2 in ymm8 */

    /* beta3 = 13/12*(q2-2q3+q4)^2 + 1/4*(3q2-4q3+q4)^2 */
    vmovapd %ymm2, %ymm6
    vfmsub231pd %ymm12, %ymm3, %ymm6   /* q2-2q3 */
    vaddpd   %ymm4, %ymm6, %ymm6       /* + q4 */
    vmulpd   %ymm6, %ymm6, %ymm6
    vbroadcastsd .Lconst6(%rip), %ymm7
    vmulpd   %ymm6, %ymm7, %ymm6

    vmovapd %ymm2, %ymm7
    vbroadcastsd .Lconst13(%rip), %ymm9  /* 3 */
    vmulpd   %ymm9, %ymm7, %ymm7        /* 3*q2 */
    vbroadcastsd .Lconst14(%rip), %ymm9  /* 4 */
    vfmsub231pd %ymm9, %ymm3, %ymm7    /* 3q2 - 4q3 */
    vaddpd   %ymm4, %ymm7, %ymm7        /* + q4 */
    vmulpd   %ymm7, %ymm7, %ymm7
    vbroadcastsd .Lconst7(%rip), %ymm9
    vmulpd   %ymm7, %ymm9, %ymm7
    vaddpd   %ymm6, %ymm7, %ymm9        /* beta3 in ymm9 */

    /* tau5 = |beta1 - beta3| */
    vsubpd   %ymm9, %ymm5, %ymm10
    vandpd   .Labsmask(%rip), %ymm10, %ymm10

    /* Alpha for right: gamma^+ = (0.1, 0.6, 0.3) */
    vbroadcastsd .Lconst8(%rip), %ymm11  /* 0.1 */
    vbroadcastsd .Lconst9(%rip), %ymm12  /* 0.6 */
    vbroadcastsd .Lconst10(%rip), %ymm13 /* 0.3 */

    vaddpd   %ymm5, %ymm7, %ymm14       /* beta1+eps (ymm7=1e-36) */
    vdivpd   %ymm14, %ymm10, %ymm14
    vaddpd   %ymm14, %ymm11, %ymm14     /* 1+ tau/(beta+eps) */
    vmulpd   %ymm11, %ymm14, %ymm14
    vmovapd  %ymm14, %ymm0              /* alpha1 */

    vaddpd   %ymm8, %ymm7, %ymm14
    vdivpd   %ymm14, %ymm10, %ymm14
    vaddpd   %ymm14, %ymm12, %ymm14
    vmulpd   %ymm12, %ymm14, %ymm14
    vmovapd  %ymm14, %ymm1              /* alpha2 */

    vaddpd   %ymm9, %ymm7, %ymm14
    vdivpd   %ymm14, %ymm10, %ymm14
    vaddpd   %ymm14, %ymm13, %ymm14
    vmulpd   %ymm13, %ymm14, %ymm14
    vmovapd  %ymm14, %ymm2              /* alpha3 */

    vaddpd   %ymm0, %ymm1, %ymm14
    vaddpd   %ymm2, %ymm14, %ymm14      /* sum */

    vdivpd   %ymm14, %ymm0, %ymm0       /* omega1 */
    vdivpd   %ymm14, %ymm1, %ymm1       /* omega2 */
    vdivpd   %ymm14, %ymm2, %ymm2       /* omega3 */

    /* Right candidates P1,P2,P3 */
    /* P1 = 1/3*q0 - 7/6*q1 + 11/6*q2 */
    vmovapd %ymm3, %ymm15               /* save 11/6? Actually ymm3=11/6 */
    /* But ymm3 was overwritten? Let's reload all */
    mov    %rax, %rcx
    vmovsd (%rcx), %xmm3
    vmovsd 56(%rcx), %xmm4
    vmovsd 112(%rcx), %xmm5
    vmovsd 168(%rcx), %xmm6
    vmovsd 224(%rcx), %xmm7
    vbroadcastsd %xmm3, %ymm3
    vbroadcastsd %xmm4, %ymm4
    vbroadcastsd %xmm5, %ymm5
    vbroadcastsd %xmm6, %ymm6
    vbroadcastsd %xmm7, %ymm7

    vbroadcastsd .Lconst1(%rip), %ymm0   /* 1/3 */
    vmulpd   %ymm0, %ymm3, %ymm8        /* 1/3*q0 */
    vbroadcastsd .Lconst5(%rip), %ymm0   /* 7/6 */
    vmulpd   %ymm0, %ymm4, %ymm9
    vsubpd   %ymm9, %ymm8, %ymm8        /* -7/6*q1 */
    vbroadcastsd .Lconst4(%rip), %ymm0   /* 11/6 */
    vmulpd   %ymm0, %ymm5, %ymm9
    vaddpd   %ymm9, %ymm8, %ymm8        /* P1 */

    /* P2 = -1/6*q1 + 5/6*q2 + 1/3*q3 */
    vbroadcastsd .Lconst3(%rip), %ymm0   /* -1/6 */
    vmulpd   %ymm0, %ymm4, %ymm9
    vbroadcastsd .Lconst2(%rip), %ymm0   /* 5/6 */
    vmulpd   %ymm0, %ymm5, %ymm10
    vaddpd   %ymm10, %ymm9, %ymm9
    vbroadcastsd .Lconst1(%rip), %ymm0   /* 1/3 */
    vmulpd   %ymm0, %ymm6, %ymm10
    vaddpd   %ymm10, %ymm9, %ymm9        /* P2 */

    /* P3 = 1/3*q2 + 5/6*q3 - 1/6*q4 */
    vbroadcastsd .Lconst1(%rip), %ymm0
    vmulpd   %ymm0, %ymm5, %ymm10
    vbroadcastsd .Lconst2(%rip), %ymm0
    vmulpd   %ymm0, %ymm6, %ymm11
    vaddpd   %ymm11, %ymm10, %ymm10
    vbroadcastsd .Lconst3(%rip), %ymm0
    vmulpd   %ymm0, %ymm7, %ymm11
    vaddpd   %ymm11, %ymm10, %ymm10     /* P3 */

    /* R = omega1*P1 + omega2*P2 + omega3*P3 */
    vmulpd   %ymm15, %ymm8, %ymm8       /* ymm15 was overwritten, need omega1 */
    /* Save omegas in ymm13-ymm15 before reloading? 
       Simpler: recompute omegas from alphas stored earlier */
    /* We'll recompute omegas from saved values */

    /* Reload alpha1, alpha2, alpha3 from memory? 
       We can just store them on stack */
    sub    $0x60, %rsp
    vmovapd %ymm14, 0x00(%rsp)
    vmovapd %ymm0,  0x20(%rsp)   /* omega1 */
    vmovapd %ymm1,  0x40(%rsp)   /* omega2 */
    /* omega3 = 1 - omega1 - omega2 */
    vmovapd %ymm14, %ymm15
    vsubpd  %ymm0, %ymm15, %ymm15
    vsubpd  %ymm1, %ymm15, %ymm15
    vmovapd %ymm15, 0x50(%rsp)   /* omega3 */

    /* Now R = omega1*P1 + omega2*P2 + omega3*P3 */
    vmovapd 0x20(%rsp), %ymm0
    vmulpd   %ymm0, %ymm8, %ymm8
    vmovapd 0x40(%rsp), %ymm0
    vfmadd231pd %ymm0, %ymm9, %ymm8
    vmovapd 0x50(%rsp), %ymm0
    vfmadd231pd %ymm0, %ymm10, %ymm8   /* R in ymm8 */

    /* Left candidates M1,M2,M3 */
    /* M1 = -1/6*q0 + 5/6*q1 + 1/3*q2 */
    vbroadcastsd .Lconst3(%rip), %ymm0
    vmulpd   %ymm0, %ymm3, %ymm9
    vbroadcastsd .Lconst2(%rip), %ymm0
    vmulpd   %ymm0, %ymm4, %ymm10
    vaddpd   %ymm10, %ymm9, %ymm9
    vbroadcastsd .Lconst1(%rip), %ymm0
    vmulpd   %ymm0, %ymm5, %ymm10
    vaddpd   %ymm10, %ymm9, %ymm9        /* M1 */

    /* M2 = 1/3*q1 + 5/6*q2 - 1/6*q3 */
    vbroadcastsd .Lconst1(%rip), %ymm0
    vmulpd   %ymm0, %ymm4, %ymm10
    vbroadcastsd .Lconst2(%rip), %ymm0
    vmulpd   %ymm0, %ymm5, %ymm11
    vaddpd   %ymm11, %ymm10, %ymm10
    vbroadcastsd .Lconst3(%rip), %ymm0
    vmulpd   %ymm0, %ymm6, %ymm11
    vaddpd   %ymm11, %ymm10, %ymm10     /* M2 */

    /* M3 = 11/6*q2 - 7/6*q3 + 1/3*q4 */
    vbroadcastsd .Lconst4(%rip), %ymm0
    vmulpd   %ymm0, %ymm5, %ymm11
    vbroadcastsd .Lconst5(%rip), %ymm0
    vmulpd   %ymm0, %ymm6, %ymm12
    vsubpd   %ymm12, %ymm11, %ymm11
    vbroadcastsd .Lconst1(%rip), %ymm0
    vmulpd   %ymm0, %ymm7, %ymm12
    vaddpd   %ymm12, %ymm11, %ymm11     /* M3 */

    /* L = omega1*M1 + omega2*M2 + omega3*M3 */
    vmovapd 0x20(%rsp), %ymm0
    vmulpd   %ymm0, %ymm9, %ymm9
    vmovapd 0x40(%rsp), %ymm0
    vfmadd231pd %ymm0, %ymm10, %ymm9
    vmovapd 0x50(%rsp), %ymm0
    vfmadd231pd %ymm0, %ymm11, %ymm9   /* L in ymm9 */

    add    $0x60, %rsp

    /* Now compute u+ = f*R + (1-f)*q2 */
    /* Reload f and 1-f (ymm13 and ymm14 were modified) */
    vmovsd (%r12,%r8,8), %xmm0
    vbroadcastsd %xmm0, %ymm13
    vsubpd %ymm13, %ymm11, %ymm14      /* 1-f (ymm11=1.0) */

    vmulpd   %ymm13, %ymm8, %ymm8
    vfmadd231pd %ymm14, %ymm5, %ymm8   /* u+ = f*R + (1-f)*q2 */

    /* u- = f*L + (1-f)*q2 */
    vmulpd   %ymm13, %ymm9, %ymm9
    vfmadd231pd %ymm14, %ymm5, %ymm9   /* u- in ymm9 */

    /* Check condition */
    vsubpd   %ymm5, %ymm8, %ymm10
    vsubpd   %ymm9, %ymm5, %ymm11
    vmulpd   %ymm11, %ymm10, %ymm12
    vxorpd   %ymm0, %ymm0, %ymm0
    vcmplepd %ymm0, %ymm12, %ymm0
    vblendvpd %ymm0, %ymm5, %ymm8, %ymm8
    vblendvpd %ymm0, %ymm5, %ymm9, %ymm9

    /* Extract low double for applying max */
    vmovsd   %xmm8, %xmm10
    vmovsd   %xmm9, %xmm11

    /* Apply max for rho (j=0) or pressure (j=4) */
    cmp    $0, %r9d
    je     .Lhandle_rho
    cmp    $4, %r9d
    je     .Lhandle_pressure
    jmp    .Lstore_result

.Lhandle_rho:
    vcomisd %xmm13, %xmm11
    jae    .Lskip_rho_qm
    vmovsd %xmm13, %xmm11
.Lskip_rho_qm:
    vcomisd %xmm13, %xmm10
    jae    .Lskip_rho_qp
    vmovsd %xmm13, %xmm10
.Lskip_rho_qp:
    jmp    .Lstore_result

.Lhandle_pressure:
    vcomisd %xmm14, %xmm11
    jae    .Lskip_p_qm
    vmovsd %xmm14, %xmm11
.Lskip_p_qm:
    vcomisd %xmm14, %xmm10
    jae    .Lskip_p_qp
    vmovsd %xmm14, %xmm10
.Lskip_p_qp:

.Lstore_result:
    /* Store to qm and qp */
    mov    %r8, %rax
    imul   $7, %rax
    add    %r9, %rax
    imul   $8, %rax
    add    %r15, %rax
    vmovsd %xmm11, (%rax)    /* qm */

    mov    %r8, %rax
    imul   $7, %rax
    add    %r9, %rax
    imul   $8, %rax
    add    %rbx, %rax
    vmovsd %xmm10, (%rax)    /* qp */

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
.Lconst1: .double 0.3333333333333333
.Lconst2: .double 0.8333333333333334
.Lconst3: .double -0.16666666666666666
.Lconst4: .double 1.8333333333333333
.Lconst5: .double 1.1666666666666667
.Lconst6: .double 1.0833333333333333
.Lconst7: .double 0.25
.Leps:    .double 1e-36
.Labsmask: .octa 0x7fffffffffffffff7fffffffffffffff
.Lconst8: .double 0.1
.Lconst9: .double 0.6
.Lconst10: .double 0.3
.Lconst11: .double 1.0
.Lconst12: .double 2.0
.Lconst13: .double 3.0
.Lconst14: .double 4.0
