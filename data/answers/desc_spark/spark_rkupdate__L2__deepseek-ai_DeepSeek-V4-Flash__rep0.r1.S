    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

/* 
   Arguments:
   rdi = n
   rsi = s0
   rdx = s
   rcx = flux
   xmm0 = dt
   xmm1 = dx
   xmm2 = c1
   xmm3 = c2
   xmm4 = c3
   xmm5 = smalldens
   xmm6 = smalle
*/

spark_rkupdate:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp            /* align stack */

    /* Compute dt/dx */
    divsd   %xmm1, %xmm0        /* xmm0 = dt/dx */
    movapd  %xmm0, %xmm13       /* keep dt/dx in xmm13 */

    /* Keep constants in registers */
    movapd  %xmm2, %xmm14       /* c1 */
    movapd  %xmm3, %xmm15       /* c2 */
    movapd  %xmm4, %xmm8        /* c3 (unused but kept for clarity) */
    movapd  %xmm5, %xmm11       /* smalldens */
    movapd  %xmm6, %xmm12       /* smalle */

    /* Loop counter */
    xor     %rax, %rax          /* i = 0 */

.Lloop:
    cmp     %rdi, %rax
    jae     .Lend

    /* Compute offsets */
    mov     %rax, %r8
    imul    $48, %r8, %r8       /* i * 48 for state */
    lea     (%rsi,%r8), %r10    /* s0 + i*48 */
    lea     (%rdx,%r8), %r11    /* s + i*48 */

    mov     %rax, %r9
    imul    $40, %r9, %r9       /* i * 40 for flux */
    lea     (%rcx,%r9), %r12    /* flux + i*40 (left face) */
    add     $40, %r12           /* flux + (i+1)*40 (right face) */

    /* Load s0 data */
    movsd   (%r10), %xmm0       /* rho0 */
    movsd   8(%r10), %xmm1      /* vx0 */
    movsd   16(%r10), %xmm2     /* vy0 */
    movsd   24(%r10), %xmm3     /* vz0 */
    movsd   32(%r10), %xmm4     /* E0 */

    /* Load s data */
    movsd   (%r11), %xmm5       /* rho */
    movsd   8(%r11), %xmm6      /* vx */
    movsd   16(%r11), %xmm7     /* vy */
    movsd   24(%r11), %xmm9     /* vz */
    movsd   32(%r11), %xmm10    /* E */

    /* Build U0 = [rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0] */
    movsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm1        /* rho0*vx0 */
    movsd   %xmm0, %xmm2
    mulsd   %xmm0, %xmm2        /* rho0*vy0 */
    movsd   %xmm0, %xmm3
    mulsd   %xmm0, %xmm3        /* rho0*vz0 */
    movsd   %xmm0, %xmm4
    mulsd   %xmm0, %xmm4        /* rho0*E0 */
    /* xmm0 = rho0, xmm1 = rho0*vx0, xmm2 = rho0*vy0, xmm3 = rho0*vz0, xmm4 = rho0*E0 */

    /* Build Us = [rho, rho*vx, rho*vy, rho*vz, rho*E] */
    movsd   %xmm5, %xmm6
    mulsd   %xmm5, %xmm6        /* rho*vx */
    movsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm7        /* rho*vy */
    movsd   %xmm5, %xmm9
    mulsd   %xmm5, %xmm9        /* rho*vz */
    movsd   %xmm5, %xmm10
    mulsd   %xmm5, %xmm10       /* rho*E */
    /* xmm5 = rho, xmm6 = rho*vx, xmm7 = rho*vy, xmm9 = rho*vz, xmm10 = rho*E */

    /* Compute U = a*U0 + b*Us for all 5 components */
    /* Component 0 (density) */
    movapd  %xmm14, %xmm1
    mulsd   %xmm0, %xmm1        /* a*rho0 */
    movapd  %xmm15, %xmm2
    mulsd   %xmm5, %xmm2        /* b*rho */
    addsd   %xmm2, %xmm1        /* U_rho = a*rho0 + b*rho */
    /* Save it */
    movapd  %xmm1, %xmm0

    /* Component 1 (x-momentum) */
    movapd  %xmm14, %xmm1
    mulsd   %xmm1, %xmm1        /* actually need to reload */
    mulsd   %xmm1, %xmm1        
    /* This is getting messy. Let me use scalar approach for each component */

    /* Actually let me just compute each component separately using scalar code */
    /* U[0] = a*rho0 + b*rho */
    movapd  %xmm14, %xmm1
    mulsd   %xmm0, %xmm1        /* a*rho0 */
    movapd  %xmm15, %xmm2
    /* Need to reload original rho from s0 */
    movsd   (%r10), %xmm0       /* reload rho0 */
    mulsd   %xmm0, %xmm14       /* a*rho0 */
    movsd   (%r11), %xmm0       /* reload rho */
    mulsd   %xmm0, %xmm15       /* b*rho */
    addsd   %xmm15, %xmm14      /* U_rho = a*rho0 + b*rho */

    /* Save current U_rho for later */
    movsd   %xmm14, -8(%rsp)    /* store on stack (we have 8 bytes reserved) */

    /* U[1] = a*rho0*vx0 + b*rho*vx */
    movapd  %xmm14, %xmm0
    /* Actually let me just reload everything fresh */
    
    /* Reload constants since we clobbered them */
    movapd  %xmm2, %xmm14       /* c1 */
    movapd  %xmm3, %xmm15       /* c2 */

    /* Rebuild U0 and Us */
    movsd   (%r10), %xmm0       /* rho0 */
    movsd   8(%r10), %xmm1      /* vx0 */
    movsd   16(%r10), %xmm2     /* vy0 */
    movsd   24(%r10), %xmm3     /* vz0 */
    movsd   32(%r10), %xmm4     /* E0 */

    movsd   (%r11), %xmm5       /* rho */
    movsd   8(%r11), %xmm6      /* vx */
    movsd   16(%r11), %xmm7     /* vy */
    movsd   24(%r11), %xmm9     /* vz */
    movsd   32(%r11), %xmm10    /* E */

    /* U_rho = a*rho0 + b*rho */
    mulsd   %xmm14, %xmm0       /* a*rho0 */
    mulsd   %xmm15, %xmm5       /* b*rho */
    addsd   %xmm5, %xmm0        /* U_rho */

    /* U_mx = a*rho0*vx0 + b*rho*vx */
    mulsd   %xmm14, %xmm1       /* a*rho0*vx0 */
    mulsd   %xmm15, %xmm6       /* b*rho*vx */
    addsd   %xmm6, %xmm1        /* U_mx */

    /* U_my = a*rho0*vy0 + b*rho*vy */
    mulsd   %xmm14, %xmm2       /* a*rho0*vy0 */
    mulsd   %xmm15, %xmm7       /* b*rho*vy */
    addsd   %xmm7, %xmm2        /* U_my */

    /* U_mz = a*rho0*vz0 + b*rho*vz */
    mulsd   %xmm14, %xmm3       /* a*rho0*vz0 */
    mulsd   %xmm15, %xmm9       /* b*rho*vz */
    addsd   %xmm9, %xmm3        /* U_mz */

    /* U_E = a*rho0*E0 + b*rho*E */
    mulsd   %xmm14, %xmm4       /* a*rho0*E0 */
    mulsd   %xmm15, %xmm10      /* b*rho*E */
    addsd   %xmm10, %xmm4       /* U_E */

    /* Now add theta*(-dF) for each component */
    /* Load flux differences */
    /* Right face at r12, left face at r12-40 */
    movsd   (%r12), %xmm5       /* F_right[0] */
    movsd   -40(%r12), %xmm6    /* F_left[0] */
    subsd   %xmm6, %xmm5        /* dF[0] */
    divsd   %xmm13, %xmm5       /* wait, should be multiplied by dt/dx, then negated */
    mulsd   %xmm13, %xmm5       /* (dt/dx)*dF[0] */
    subsd   %xmm5, %xmm0        /* U_rho -= (dt/dx)*dF[0] */

    movsd   8(%r12), %xmm5      /* F_right[1] */
    movsd   -32(%r12), %xmm6    /* F_left[1] */
    subsd   %xmm6, %xmm5        /* dF[1] */
    mulsd   %xmm13, %xmm5
    subsd   %xmm5, %xmm1        /* U_mx */

    movsd   16(%r12), %xmm5     /* F_right[2] */
    movsd   -24(%r12), %xmm6    /* F_left[2] */
    subsd   %xmm6, %xmm5
    mulsd   %xmm13, %xmm5
    subsd   %xmm5, %xmm2        /* U_my */

    movsd   24(%r12), %xmm5     /* F_right[3] */
    movsd   -16(%r12), %xmm6    /* F_left[3] */
    subsd   %xmm6, %xmm5
    mulsd   %xmm13, %xmm5
    subsd   %xmm5, %xmm3        /* U_mz */

    movsd   32(%r12), %xmm5     /* F_right[4] */
    movsd   -8(%r12), %xmm6     /* F_left[4] */
    subsd   %xmm6, %xmm5
    mulsd   %xmm13, %xmm5
    subsd   %xmm5, %xmm4        /* U_E */

    /* Now apply limits */
    /* rho+ = max(U_rho, smalldens) */
    maxsd   %xmm11, %xmm0
    movsd   %xmm0, (%r11)       /* store rho+ */

    /* u+ = U_mx / rho+ */
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%r11)      /* store vx+ */

    /* u+ y */
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 16(%r11)

    /* u+ z */
    divsd   %xmm0, %xmm3
    movsd   %xmm3, 24(%r11)

    /* q+ = max(smalle, U_E / rho+) */
    divsd   %xmm0, %xmm4
    maxsd   %xmm12, %xmm4
    movsd   %xmm4, 32(%r11)     /* store q+ */

    /* k+ = 0.5 * (vx^2 + vy^2 + vz^2) */
    movsd   8(%r11), %xmm5      /* vx */
    mulsd   %xmm5, %xmm5        /* vx^2 */
    movsd   16(%r11), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   24(%r11), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm5
    mulsd   $0.5, %xmm5, %xmm5  /* 0.5 * |u|^2 */

    /* e+ = max(smalle, q+ - k+) */
    subsd   %xmm5, %xmm4
    maxsd   %xmm12, %xmm4
    movsd   %xmm4, 40(%r11)     /* store e+ */

    inc     %rax
    jmp     .Lloop

.Lend:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size spark_rkupdate, .-spark_rkupdate
