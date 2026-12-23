    .equ  DF_RHO_L,   0
    .equ  DF_RHO_R,   8
    .equ  DF_U_L,     16
    .equ  DF_U_R,     24
    .equ  DF_V_L,     32
    .equ  DF_V_R,     40
    .equ  DF_W_L,     48
    .equ  DF_W_R,     56
    .equ  DF_P_L,     64
    .equ  DF_P_R,     72
    .equ  DF_GAMMA_L, 80
    .equ  DF_GAMMA_R, 88
    .equ  DF_RE_L,    96
    .equ  DF_RE_R,    104
    .equ  DF_C_L,     112
    .equ  DF_C_R,     120
    .equ  DF_SL,      128
    .equ  DF_SR,      136

    .equ  DF_UL,      144
    .equ  DF_UR,      192
    .equ  DF_FL,      240
    .equ  DF_FR,      288
    .equ  DF_QS,      336
    .equ  DF_PS,      344
    .equ  DF_D,       352
    .equ  DF_TMP,     360

    .equ  DF_STSIZE,  384

    .section .rodata
    .align 8
.LChalf:
    .double 0.5

    .text

/* Compute E, U, and F for one side. */
.macro CALC_SIDE BASE, UOFF, FOFF
    vmovsd  \BASE(%rsp),      %xmm1
    vmovsd  \BASE+16(%rsp),   %xmm2
    vmovsd  \BASE+32(%rsp),   %xmm3
    vmovsd  \BASE+48(%rsp),   %xmm4
    vmovsd  \BASE+64(%rsp),   %xmm5
    vmovsd  \BASE+96(%rsp),   %xmm6

    /* E = 0.5*rho*(u^2+v^2+w^2)+internal_energy */
    vmulsd  %xmm2, %xmm2, %xmm7
    vmulsd  %xmm3, %xmm3, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm4, %xmm4, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  .LChalf(%rip), %xmm8
    vmulsd  %xmm1, %xmm8, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8

    vmulsd  %xmm1, %xmm2,  %xmm9
    vmulsd  %xmm1, %xmm3,  %xmm10
    vmulsd  %xmm1, %xmm4,  %xmm11

    vmovsd  %xmm1,  \UOFF(%rsp)
    vmovsd  %xmm9,  \UOFF+8(%rsp)
    vmovsd  %xmm10, \UOFF+16(%rsp)
    vmovsd  %xmm11, \UOFF+24(%rsp)
    vmovsd  %xmm8,  \UOFF+32(%rsp)

    vmovsd  %xmm9, \FOFF(%rsp)

    vmulsd  %xmm9, %xmm2, %xmm12
    vaddsd  %xmm5, %xmm12, %xmm12
    vmovsd  %xmm12, \FOFF+8(%rsp)

    vmulsd  %xmm9, %xmm3, %xmm12
    vmovsd  %xmm12, \FOFF+16(%rsp)

    vmulsd  %xmm9, %xmm4, %xmm12
    vmovsd  %xmm12, \FOFF+24(%rsp)

    vaddsd  %xmm5, %xmm8, %xmm12
    vmulsd  %xmm2, %xmm12, %xmm12
    vmovsd  %xmm12, \FOFF+32(%rsp)
.endm


    .globl spark_riemann
    .type  spark_riemann, @function
spark_riemann:
    subq    $DF_STSIZE, %rsp

    leaq    1(%rdi), %r10           /* loop over faces 0 through n */
    movq    %rdx, %rax              /* qp + 56*f: state left of face */
    movq    %rsi, %r11              /* qm + 56*f: state right of face */

.Lface_loop:
    vmovsd  0(%rax),  %xmm1
    vmovsd  %xmm1, DF_RHO_L(%rsp)
    vmovsd  8(%rax),  %xmm1
    vmovsd  %xmm1, DF_U_L(%rsp)
    vmovsd  16(%rax), %xmm1
    vmovsd  %xmm1, DF_V_L(%rsp)
    vmovsd  24(%rax), %xmm1
    vmovsd  %xmm1, DF_W_L(%rsp)
    vmovsd  32(%rax), %xmm1
    vmovsd  %xmm1, DF_P_L(%rsp)
    vmovsd  40(%rax), %xmm1
    vmovsd  %xmm1, DF_GAMMA_L(%rsp)
    vmovsd  48(%rax), %xmm1
    vmovsd  %xmm1, DF_RE_L(%rsp)

    vmovsd  0(%r11),  %xmm1
    vmovsd  %xmm1, DF_RHO_R(%rsp)
    vmovsd  8(%r11),  %xmm1
    vmovsd  %xmm1, DF_U_R(%rsp)
    vmovsd  16(%r11), %xmm1
    vmovsd  %xmm1, DF_V_R(%rsp)
    vmovsd  24(%r11), %xmm1
    vmovsd  %xmm1, DF_W_R(%rsp)
    vmovsd  32(%r11), %xmm1
    vmovsd  %xmm1, DF_P_R(%rsp)
    vmovsd  40(%r11), %xmm1
    vmovsd  %xmm1, DF_GAMMA_R(%rsp)
    vmovsd  48(%r11), %xmm1
    vmovsd  %xmm1, DF_RE_R(%rsp)

    /* if any value x has 0 < x < tiny, output the zero flux */
    vxorpd  %xmm1, %xmm1, %xmm1

    vmovsd  DF_RHO_L(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jbe     .Lnottiny1
    vucomisd %xmm0, %xmm2
    jb      .Lzero_flux
.Lnottiny1:
    vmovsd  DF_RHO_R(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jbe     .Lnottiny2
    vucomisd %xmm0, %xmm2
    jb      .Lzero_flux
.Lnottiny2:
    vmovsd  DF_P_L(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jbe     .Lnottiny3
    vucomisd %xmm0, %xmm2
    jb      .Lzero_flux
.Lnottiny3:
    vmovsd  DF_P_R(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jbe     .Lnottiny4
    vucomisd %xmm0, %xmm2
    jb      .Lzero_flux
.Lnottiny4:

    vmovsd  DF_GAMMA_L(%rsp), %xmm1
    vmulsd  DF_P_L(%rsp), %xmm1, %xmm1
    vdivsd  DF_RHO_L(%rsp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, DF_C_L(%rsp)

    vmovsd  DF_GAMMA_R(%rsp), %xmm1
    vmulsd  DF_P_R(%rsp), %xmm1, %xmm1
    vdivsd  DF_RHO_R(%rsp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, DF_C_R(%rsp)

    vmovsd  DF_U_L(%rsp), %xmm1
    vsubsd  DF_C_L(%rsp), %xmm1, %xmm1
    vmovsd  DF_U_R(%rsp), %xmm2
    vsubsd  DF_C_R(%rsp), %xmm2, %xmm2
    vminsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, DF_SL(%rsp)

    vmovsd  DF_U_L(%rsp), %xmm1
    vaddsd  DF_C_L(%rsp), %xmm1, %xmm1
    vmovsd  DF_U_R(%rsp), %xmm2
    vaddsd  DF_C_R(%rsp), %xmm2, %xmm2
    vmaxsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, DF_SR(%rsp)

    CALC_SIDE DF_RHO_L, DF_UL, DF_FL
    CALC_SIDE DF_RHO_R, DF_UR, DF_FR

    testq   %r8, %r8
    jz      .Lhllc
    movq    (%rcx), %rdi
    orq     8(%rcx), %rdi
    jnz     .Lhlle


.Lhllc:
    vxorpd  %xmm1, %xmm1, %xmm1

    /* if SL >= 0, the flux is F_L */
    vmovsd  DF_SL(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jae     .Lcopy_fl

    /*
     * qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L)
     *       + p_L-p_R)
     *      / (rho_R*(SR-u_R)-rho_L*(SL-u_L))
     */
    vmovsd  DF_RHO_R(%rsp), %xmm2
    vmulsd  DF_U_R(%rsp), %xmm2, %xmm2
    vmovsd  DF_SR(%rsp), %xmm3
    vsubsd  DF_U_R(%rsp), %xmm3, %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2

    vmovsd  DF_RHO_L(%rsp), %xmm4
    vmulsd  DF_U_L(%rsp), %xmm4, %xmm4
    vmovsd  DF_SL(%rsp), %xmm5
    vsubsd  DF_U_L(%rsp), %xmm5, %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4

    vsubsd  %xmm4, %xmm2, %xmm2
    vmovsd  DF_P_L(%rsp), %xmm4
    vsubsd  DF_P_R(%rsp), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vmovsd  DF_RHO_R(%rsp), %xmm4
    vmovsd  DF_SR(%rsp), %xmm5
    vsubsd  DF_U_R(%rsp), %xmm5, %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmovsd  DF_RHO_L(%rsp), %xmm5
    vmovsd  DF_SL(%rsp), %xmm6
    vsubsd  DF_U_L(%rsp), %xmm6, %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4

    vdivsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, DF_QS(%rsp)

    /* ps = rho_L*(SL-u_L)*(qs-u_L)+p_L */
    vmovsd  DF_RHO_L(%rsp), %xmm4
    vmovsd  DF_SL(%rsp), %xmm5
    vsubsd  DF_U_L(%rsp), %xmm5, %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm2, %xmm5
    vsubsd  DF_U_L(%rsp), %xmm5, %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  DF_P_L(%rsp), %xmm4, %xmm4
    vmovsd  %xmm4, DF_PS(%rsp)

    if (vardiat) == FALSE:
        pass

select_center:
    vmaes round key,state,state


select_center:
    vmovsd  DF_QS(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jae select_left

    vmovsd  DF_SR(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jae select_right

    jmp     .Lcopy_fr

select_left:
    vmovsd  DF_SL(%rsp), %xmm0
    leaq    DF_RHO_L(%rsp), %rdi
    leaq    DF_UL(%rsp), %rsi
    leaq    DF_FL(%rsp), %rdx
    jmp     .Lselect_common

select_right:
    vmovsd  DF_SR(%rsp), %xmm0
    leaq    DF_RHO_R(%rsp), %rdi
    leaq    DF_UR(%rsp), %rsi
    leaq    DF_FR(%rsp), %rdx
    jmp     .Lselect_common

.Lselect_common:
    vmovsd  %xmm0, DF_TMP(%rsp)

    /* d = S-qs, t = (S-u_K)/d */
    vmovsd  %xmm0, %xmm1
    vsubsd  DF_QS(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, DF_D(%rsp)
    vmovsd  %xmm0, %xmm2
    vsubsd  16(%rdi), %xmm2, %xmm2
    vdivsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rdi), %xmm3

    /* component 0: rho_K*(S-u_K)/d */
    vmulsd  %xmm2, %xmm3, %xmm4
    vmovsd  %xmm4, %xmm5
    vsubsd  (%rsi), %xmm5, %xmm5
    vmulsd  %xmm5, %xmm0, %xmm6
    vaddsd  (%rdx), %xmm6, %xmm6
    vmovsd  %xmm6, 0(%r9)

    /* component 1: star density times qs */
    vmulsd  DF_QS(%rsp), %xmm4, %xmm5
    vsubsd  8(%rsi), %xmm5, %xmm5
    vmulsd  %xmm5, %xmm0, %xmm6
    vaddsd  8(%rdx), %xmm6, %xmm6
    vmovsd  %xmm6, 8(%r9)

    /* component 2 */
    vmulsd  32(%rdi), %xmm3, %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vsubsd  16(%rsi), %xmm5, %xmm5
    vmulsd  %xmm5, %xmm0, %xmm6
    vaddsd  16(%rdx), %xmm6, %xmm6
    vmovsd  %xmm6, 16(%r9)

    /* component 3 */
    vmulsd  48(%rdi), %xmm3, %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vsubsd  24(%rsi), %xmm5, %xmm5
    vmulsd  %xmm5, %xmm0, %xmm6
    vaddsd  24(%rdx), %xmm6, %xmm6
    vmovsd  %xmm6, 24(%r9)

    /* energy component */
    vmulsd  32(%rsi), %xmm2, %xmm5

    vmovsd  DF_PS(%rsp), %xmm6
    vmulsd  DF_QS(%rsp), %xmm6, %xmm6
    vmovsd  64(%rdi), %xmm7
    vmulsd  16(%rdi), %xmm7, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vdivsd  DF_D(%rsp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5

    vsubsd  32(%rsi), %xmm5, %xmm5
    vmulsd  %xmm5, %xmm0, %xmm6
    vaddsd  32(%rdx), %xmm6, %xmm6
    vmovsd  %xmm6, 32(%r9)
    jmp     .Lnext_face


.Lhlle:
    vxorpd  %xmm1, %xmm1, %xmm1

    /* if SL > 0, the flux is F_L */
    vmovsd  DF_SL(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    ja      .Lcopy_fl

    /* else if SR < 0, the flux is F_R */
    vmovsd  DF_SR(%rsp), %xmm2
    vucomisd %xmm1, %xmm2
    jb      .Lcopy_fr

    vbroadcastsd DF_SR(%rsp), %ymm7
    vbroadcastsd DF_SL(%rsp), %ymm8

    /* first four HLLE components */
    vmulpd  DF_FL(%rsp), %ymm7, %ymm0
    vmulpd  DF_FR(%rsp), %ymm8, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0

    vmovupd DF_UR(%rsp), %ymm1
    vsubpd  DF_UL(%rsp), %ymm1, %ymm1
    vmulpd  %ymm8, %ymm7, %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovsd  DF_SR(%rsp), %xmm3
    vsubsd  DF_SL(%rsp), %xmm3, %xmm3
    vbroadcastsd %xmm3, %ymm3
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r9)

    /* fifth HLLE component */
    vmovsd  DF_FL+32(%rsp), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  DF_FR+32(%rsp), %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0

    vmovsd  DF_UR+32(%rsp), %xmm1
    vsubsd  DF_UL+32(%rsp), %xmm1, %xmm1
    vmulsd  %xmm8, %xmm7, %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmovsd  DF_SR(%rsp), %xmm3
    vsubsd  DF_SL(%rsp), %xmm3, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext_face


.Lcopy_fl:
    vmovupd DF_FL(%rsp), %ymm0
    vmovupd %ymm0, 0(%r9)
    vmovsd  DF_FL+32(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext_face

.Lcopy_fr:
    vmovupd DF_FR(%rsp), %ymm0
    vmovupd %ymm0, 0(%r9)
    vmovsd  DF_FR+32(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext_face


.Lzero_flux:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r9)
    vmovsd  %xmm0, 32(%r9)


.Lnext_face:
    addq    $56, %rax
    addq    $56, %r11
    addq    $8,  %rcx
    addq    $40, %r9
    decq    %r10
    jne     .Lface_loop

    addq    $DF_STSIZE, %rsp
    vzeroupper
    ret
    .size spark_riemann, .-spark_riemann
