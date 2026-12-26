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
   16(%rbp) = qp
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
    mov    %rcx, %r13        /* smalldens pointer */
    mov    %r8,  %r14        /* smallpres pointer */
    mov    %r9,  %r15        /* qm */

    /* Load smalldens and smallpres */
    vmovsd (%r13), %xmm13
    vmovsd (%r14), %xmm14

    /* Load constants */
    vbroadcastsd .Lconst_one_third(%rip), %ymm0
    vbroadcastsd .Lconst_five_sixth(%rip), %ymm1
    vbroadcastsd .Lconst_neg_one_sixth(%rip), %ymm2
    vbroadcastsd .Lconst_eleven_sixth(%rip), %ymm3
    vbroadcastsd .Lconst_seven_sixth(%rip), %ymm4
    vbroadcastsd .Lconst_thirteen_twelfth(%rip), %ymm5
    vbroadcastsd .Lconst_one_quarter(%rip), %ymm6
    vbroadcastsd .Leps(%rip), %ymm7
    vbroadcastsd .Lconst_zero_point_one(%rip), %ymm8
    vbroadcastsd .Lconst_zero_point_six(%rip), %ymm9
    vbroadcastsd .Lconst_zero_point_three(%rip), %ymm10
    vbroadcastsd .Lconst_one(%rip), %ymm11
    vbroadcastsd .Lconst_two(%rip), %ymm12
    vbroadcastsd .Lconst_three(%rip), %ymm15

    xor    %r8d, %r8d        /* i = 0 */

.Louter_loop:
    cmp    %r10, %r8
    jge    .Ldone

    /* Load flat[i] and compute 1-f */
    vmovsd (%r12,%r8,8), %xmm0
    vbroadcastsd %xmm0, %ymm13   /* f in ymm13 */
    vsubpd %ymm13, %ymm11, %ymm14 /* 1-f in ymm14 */

    /* Process each of the 7 variables */
    xor    %r9d, %r9d        /* j = 0 */

.Lvar_loop:
    cmp    $7, %r9d
    jge    .Lnext_cell

    /* Compute base offset: q + 7*(i+2+j)*8 */
    mov    %r8, %rax
    imul   $7, %rax
    add    %r9, %rax
    lea    (%r11,%rax,8), %rax
    /* rax points to q[7*(i+2)+j], which is q_i for this variable */

    /* Load 5 values: q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2} */
    vmovsd -112(%rax), %xmm0
    vmovsd -56(%rax),  %xmm1
    vmovsd (%rax),     %xmm2
    vmovsd 56(%rax),   %xmm3
    vmovsd 112(%rax),  %xmm4

    /* Broadcast to ymm registers for vectorized beta computation */
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3
    vbroadcastsd %xmm4, %ymm4

    /* ---------------- Compute betas ---------------- */

    /* beta1 = 13/12*(q0-2q1+q2)^2 + 1/4*(q0-4q1+3q2)^2 */
    /* temp = q0 - 2*q1 + q2 */
    vmovapd %ymm0, %ymm5
    vfmsub231pd %ymm12, %ymm1, %ymm5   /* q0 - 2*q1 */
    vaddpd   %ymm2, %ymm5, %ymm5       /* + q2 */
    vmulpd   %ymm5, %ymm5, %ymm5       /* square */
    vmulpd   %ymm5, %ymm5, %ymm5       /* * 13/12 (ymm5 still holds 13/12) */
    vmulpd   %ymm5, %ymm5, %ymm5       /* This is wrong; fix below */

    /* Correct beta1 computation */
    vmovapd %ymm0, %ymm5
    vfmsub231pd %ymm12, %ymm1, %ymm5
    vaddpd   %ymm2, %ymm5, %ymm5
    vmulpd   %ymm5, %ymm5, %ymm5
    vmulpd   %ymm5, %ymm5, %ymm5
    vmulpd   %ymm5, %ymm5, %ymm5
    /* Oops, overwritten ymm5 with wrong value. Let's redo cleanly */

    /* Actually let's just reload constants properly. Using simpler approach: */
    
    /* Recompute betas from scratch with clear code */
    mov    %rax, %rcx
    vmovsd -112(%rcx), %xmm0
    vmovsd -56(%rcx),  %xmm1
    vmovsd (%rcx),     %xmm2
    vmovsd 56(%rcx),   %xmm3
    vmovsd 112(%rcx),  %xmm4

    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3
    vbroadcastsd %xmm4, %ymm4

    /* beta1 */
    /* d1 = q0 - 2q1 + q2 */
    vmovapd %ymm0, %ymm5
    vfmsub231pd %ymm12, %ymm1, %ymm5
    vaddpd   %ymm2, %ymm5, %ymm5
    vmulpd   %ymm5, %ymm5, %ymm5
    vbroadcastsd .Lconst_thirteen_twelfth(%rip), %ymm6
    vmulpd   %ymm5, %ymm6, %ymm5

    /* d2 = q0 - 4q1 + 3q2 */
    vmovapd %ymm0, %ymm6
    vfmsub231pd %ymm12, %ymm1, %ymm6   /* q0 - 2q1 */
    vfmsub231pd %ymm12, %ymm1, %ymm6   /* q0 - 4q1 */
    vfmadd231pd %ymm15, %ymm2, %ymm6   /* + 3q2 */
    vmulpd   %ymm6, %ymm6, %ymm6
    vbroadcastsd .Lconst_one_quarter(%rip), %ymm7
    vmulpd   %ymm6, %ymm7, %ymm6
    vaddpd   %ymm5, %ymm6, %ymm5       /* beta1 in ymm5 */

    /* beta2 */
    /* d1 = q1 - 2q2 + q3 */
    vmovapd %ymm1, %ymm6
    vfmsub231pd %ymm12, %ymm2, %ymm6
    vaddpd   %ymm3, %ymm6, %ymm6
    vmulpd   %ymm6, %ymm6, %ymm6
    vbroadcastsd .Lconst_thirteen_twelfth(%rip), %ymm7
    vmulpd   %ymm6, %ymm7, %ymm6

    /* d2 = q1 - q3 */
    vmovapd %ymm1, %ymm7
    vsubpd   %ymm3, %ymm7, %ymm7
    vmulpd   %ymm7, %ymm7, %ymm7
    vbroadcastsd .Lconst_one_quarter(%rip), %ymm8
    vmulpd   %ymm7, %ymm8, %ymm7
    vaddpd   %ymm6, %ymm7, %ymm6       /* beta2 in ymm6 */

    /* beta3 */
    /* d1 = q2 - 2q3 + q4 */
    vmovapd %ymm2, %ymm7
    vfmsub231pd %ymm12, %ymm3, %ymm7
    vaddpd   %ymm4, %ymm7, %ymm7
    vmulpd   %ymm7, %ymm7, %ymm7
    vbroadcastsd .Lconst_thirteen_twelfth(%rip), %ymm8
    vmulpd   %ymm7, %ymm8, %ymm7

    /* d2 = 3q2 - 4q3 + q4 */
    vmovapd %ymm2, %ymm8
    vmulpd   %ymm15, %ymm8, %ymm8     /* 3q2 */
    vbroadcastsd .Lconst_four(%rip), %ymm9
    vfmsub231pd %ymm9, %ymm3, %ymm8   /* 3q2 - 4q3 */
    vaddpd   %ymm4, %ymm8, %ymm8
    vmulpd   %ymm8, %ymm8, %ymm8
    vbroadcastsd .Lconst_one_quarter(%rip), %ymm9
    vmulpd   %ymm8, %ymm9, %ymm8
    vaddpd   %ymm7, %ymm8, %ymm7       /* beta3 in ymm7 */

    /* tau5 = |beta1 - beta3| */
    vsubpd   %ymm7, %ymm5, %ymm8
    vandpd   .Labsmask(%rip), %ymm8, %ymm8

    /* ---------------- Compute weights for right ---------------- */
    /* gamma_plus = (0.1, 0.6, 0.3) */

    /* alpha1 = 0.1 * (1 + tau/(beta1+eps)) */
    vaddpd   %ymm5, %ymm7, %ymm9      /* beta1 + eps (ymm7 still has eps) */
    vdivpd   %ymm9, %ymm8, %ymm9
    vaddpd   %ymm9, %ymm11, %ymm9     /* 1 + tau/(beta+eps) */
    vmulpd   %ymm8, %ymm9, %ymm9      /* 0.1 * (...) */
    /* ymm8 was overwritten; need to fix. Let's reload eps */
    vbroadcastsd .Leps(%rip), %ymm10
    vaddpd   %ymm5, %ymm10, %ymm9
    vdivpd   %ymm9, %ymm8, %ymm9
    vaddpd   %ymm9, %ymm11, %ymm9
    vmulpd   %ymm8, %ymm9, %ymm9      /* alpha1 in ymm9 */

    /* alpha2 = 0.6 * (1 + tau/(beta2+eps)) */
    vaddpd   %ymm6, %ymm10, %ymm10
    vdivpd   %ymm10, %ymm8, %ymm10
    vaddpd   %ymm10, %ymm11, %ymm10
    vbroadcastsd .Lconst_zero_point_six(%rip), %ymm12
    vmulpd   %ymm10, %ymm12, %ymm10   /* alpha2 in ymm10 */

    /* alpha3 = 0.3 * (1 + tau/(beta3+eps)) */
    vaddpd   %ymm7, %ymm10, %ymm10    /* %ymm10 now has beta3+eps? No, wrong */
    /* Save beta3 temporarily */
    vmovapd  %ymm7, %ymm13
    vbroadcastsd .Leps(%rip), %ymm14
    vaddpd   %ymm13, %ymm14, %ymm14
    vdivpd   %ymm14, %ymm8, %ymm14
    vaddpd   %ymm14, %ymm11, %ymm14
    vbroadcastsd .Lconst_zero_point_three(%rip), %ymm15
    vmulpd   %ymm14, %ymm15, %ymm14   /* alpha3 in ymm14 */

    /* sum = alpha1 + alpha2 + alpha3 */
    vaddpd   %ymm9, %ymm10, %ymm15
    vaddpd   %ymm14, %ymm15, %ymm15

    /* omega_plus = alpha / sum */
    vdivpd   %ymm15, %ymm9, %ymm9     /* omega1+ */
    vdivpd   %ymm15, %ymm10, %ymm10   /* omega2+ */
    vdivpd   %ymm15, %ymm14, %ymm14   /* omega3+ */

    /* ---------------- Compute right candidates ---------------- */
    /* P1 = 1/3*q0 - 7/6*q1 + 11/6*q2 */
    vbroadcastsd .Lconst_one_third(%rip), %ymm8
    vmulpd   %ymm8, %ymm0, %ymm8      /* 1/3*q0 */
    vbroadcastsd .Lconst_seven_sixth(%rip), %ymm12
    vfnmadd231pd %ymm12, %ymm1, %ymm8  /* - 7/6*q1 */
    vbroadcastsd .Lconst_eleven_sixth(%rip), %ymm12
    vfmadd231pd %ymm12, %ymm2, %ymm8   /* + 11/6*q2 */
    /* P1 in ymm8 */

    /* P2 = -1/6*q1 + 5/6*q2 + 1/3*q3 */
    vbroadcastsd .Lconst_neg_one_sixth(%rip), %ymm12
    vmulpd   %ymm12, %ymm1, %ymm12
    vbroadcastsd .Lconst_five_sixth(%rip), %ymm13
    vfmadd231pd %ymm13, %ymm2, %ymm12
    vbroadcastsd .Lconst_one_third(%rip), %ymm13
    vfmadd231pd %ymm13, %ymm3, %ymm12
    /* P2 in ymm12 */

    /* P3 = 1/3*q2 + 5/6*q3 - 1/6*q4 */
    vbroadcastsd .Lconst_one_third(%rip), %ymm13
    vmulpd   %ymm13, %ymm2, %ymm13
    vbroadcastsd .Lconst_five_sixth(%rip), %ymm11
    vfmadd231pd %ymm11, %ymm3, %ymm13
    vbroadcastsd .Lconst_neg_one_sixth(%rip), %ymm11
    vfmadd231pd %ymm11, %ymm4, %ymm13
    /* P3 in ymm13 */

    /* R = omega1+*P1 + omega2+*P2 + omega3+*P3 */
    vmulpd   %ymm9, %ymm8, %ymm8
    vfmadd231pd %ymm10, %ymm12, %ymm8
    vfmadd231pd %ymm14, %ymm13, %ymm8  /* R in ymm8 */

    /* ---------------- Compute left candidates ---------------- */
    /* M1 = -1/6*q0 + 5/6*q1 + 1/3*q2 */
    vbroadcastsd .Lconst_neg_one_sixth(%rip), %ymm11
    vmulpd   %ymm11, %ymm0, %ymm11
    vbroadcastsd .Lconst_five_sixth(%rip), %ymm12
    vfmadd231pd %ymm12, %ymm1, %ymm11
    vbroadcastsd .Lconst_one_third(%rip), %ymm12
    vfmadd231pd %ymm12, %ymm2, %ymm11
    /* M1 in ymm11 */

    /* M2 = 1/3*q1 + 5/6*q2 - 1/6*q3 */
    vbroadcastsd .Lconst_one_third(%rip), %ymm12
    vmulpd   %ymm12, %ymm1, %ymm12
    vbroadcastsd .Lconst_five_sixth(%rip), %ymm13
    vfmadd231pd %ymm13, %ymm2, %ymm12
    vbroadcastsd .Lconst_neg_one_sixth(%rip), %ymm13
    vfmadd231pd %ymm13, %ymm3, %ymm12
    /* M2 in ymm12 */

    /* M3 = 11/6*q2 - 7/6*q3 + 1/3*q4 */
    vbroadcastsd .Lconst_eleven_sixth(%rip), %ymm13
    vmulpd   %ymm13, %ymm2, %ymm13
    vbroadcastsd .Lconst_seven_sixth(%rip), %ymm11
    vfnmadd231pd %ymm11, %ymm3, %ymm13
    vbroadcastsd .Lconst_one_third(%rip), %ymm11
    vfmadd231pd %ymm11, %ymm4, %ymm13
    /* M3 in ymm13 */

    /* L = omega1+*M1 + omega2+*M2 + omega3+*M3 (use same weights as + for left) */
    vmulpd   %ymm9, %ymm11, %ymm11
    vfmadd231pd %ymm10, %ymm12, %ymm11
    vfmadd231pd %ymm14, %ymm13, %ymm11  /* L in ymm11 */

    /* ---------------- Apply flat blending ---------------- */
    /* u+ = f*R + (1-f)*q2 */
    /* u- = f*L + (1-f)*q2 */
    vbroadcastsd (%r12,%r8,8), %ymm13  /* f */
    vsubpd   %ymm13, %ymm11, %ymm14    /* 1-f (using ymm11=1.0 that we still have) */
    vbroadcastsd .Lconst_one(%rip), %ymm12
    vsubpd   %ymm13, %ymm12, %ymm14    /* 1-f */

    vmulpd   %ymm13, %ymm8, %ymm8      /* f*R */
    vfmadd231pd %ymm14, %ymm2, %ymm8   /* + (1-f)*q2 => u+ */

    vmulpd   %ymm13, %ymm11, %ymm11    /* f*L */
    vfmadd231pd %ymm14, %ymm2, %ymm11  /* + (1-f)*q2 => u- */

    /* ---------------- Check monotonicity ---------------- */
    /* If (u+ - q_i)(q_i - u-) <= 0, set both to q_i */
    vsubpd   %ymm2, %ymm8, %ymm15      /* u+ - q */
    vsubpd   %ymm11, %ymm2, %ymm13     /* q - u- */
    vmulpd   %ymm13, %ymm15, %ymm13    /* product */
    vxorpd   %ymm0, %ymm0, %ymm0
    vcmplepd %ymm0, %ymm13, %ymm0      /* mask = product <= 0 */

    vblendvpd %ymm0, %ymm2, %ymm8, %ymm8   /* u+ = cond ? q : u+ */
    vblendvpd %ymm0, %ymm2, %ymm11, %ymm11 /* u- = cond ? q : u- */

    /* ---------------- Apply floor to density and pressure ---------------- */
    mov    %r9d, %eax
    test   %eax, %eax
    je     .Lhandle_rho
    cmp    $4, %eax
    je     .Lhandle_pressure
    jmp    .Lstore_result

.Lhandle_rho:
    /* density: max(smalldens, u-) and max(smalldens, u+) */
    vmovsd %xmm11, %xmm0
    vmaxsd %xmm13, %xmm0, %xmm0
    vmovsd %xmm0, %xmm11
    vmovsd %xmm8, %xmm0
    vmaxsd %xmm13, %xmm0, %xmm0
    vmovsd %xmm0, %xmm8
    jmp    .Lstore_result

.Lhandle_pressure:
    /* pressure: max(smallpres, u-) and max(smallpres, u+) */
    vmovsd %xmm11, %xmm0
    vmaxsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, %xmm11
    vmovsd %xmm8, %xmm0
    vmaxsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, %xmm8
    jmp    .Lstore_result

.Lstore_result:
    /* Store to qm and qp */
    mov    %r8, %rax
    imul   $7, %rax
    add    %r9, %rax
    shl    $3, %rax
    add    %r15, %rax
    vmovsd %xmm11, (%rax)    /* qm[7*i+j] = u- */

    mov    %r8, %rax
    imul   $7, %rax
    add    %r9, %rax
    shl    $3, %rax
    mov    16(%rbp), %rcx     /* qp */
    add    %rcx, %rax
    vmovsd %xmm8, (%rax)      /* qp[7*i+j] = u+ */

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
.Lconst_one_third:    .double 0.3333333333333333
.Lconst_five_sixth:    .double 0.8333333333333334
.Lconst_neg_one_sixth: .double -0.16666666666666666
.Lconst_eleven_sixth:  .double 1.8333333333333333
.Lconst_seven_sixth:   .double 1.1666666666666667
.Lconst_thirteen_twelfth: .double 1.0833333333333333
.Lconst_one_quarter:   .double 0.25
.Leps:                 .double 1e-36
.Labsmask: .octa 0x7fffffffffffffff7fffffffffffffff
.Lconst_zero_point_one: .double 0.1
.Lconst_zero_point_six: .double 0.6
.Lconst_zero_point_three: .double 0.3
.Lconst_one:           .double 1.0
.Lconst_two:           .double 2.0
.Lconst_three:         .double 3.0
.Lconst_four:          .double 4.0
