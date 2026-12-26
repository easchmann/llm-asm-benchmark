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

    /* Compute dt/dx and store it */
    divsd   %xmm1, %xmm0        /* xmm0 = dt/dx */
    movapd  %xmm0, %xmm13       /* keep dt/dx in xmm13 */

    /* Keep constants in registers */
    movapd  %xmm2, %xmm14       /* c1 */
    movapd  %xmm3, %xmm15       /* c2 */
    movapd  %xmm4, %xmm8        /* c3 (unused, but keep for clarity) */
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
    /* Use xmm0 = rho0, xmm1 = rho0*vx0, xmm2 = rho0*vy0, xmm3 = rho0*vz0, xmm4 = rho0*E0 */
    movsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm1        /* rho0*vx0 */
    movsd   %xmm0, %xmm2
    mulsd   %xmm0, %xmm2        /* rho0*vy0 */
    movsd   %xmm0, %xmm3
    mulsd   %xmm0, %xmm3        /* rho0*vz0 */
    movsd   %xmm0, %xmm4
    mulsd   %xmm0, %xmm4        /* rho0*E0 */

    /* Build Us = [rho, rho*vx, rho*vy, rho*vz, rho*E] */
    /* Use xmm5 = rho, xmm6 = rho*vx, xmm7 = rho*vy, xmm9 = rho*vz, xmm10 = rho*E */
    movsd   %xmm5, %xmm6
    mulsd   %xmm5, %xmm6        /* rho*vx */
    movsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm7        /* rho*vy */
    movsd   %xmm5, %xmm9
    mulsd   %xmm5, %xmm9        /* rho*vz */
    movsd   %xmm5, %xmm10
    mulsd   %xmm5, %xmm10       /* rho*E */

    /* Now compute U = a*U0 + b*Us for all 5 components */
    /* Component 0: U_rho = a*rho0 + b*rho */
    movapd  %xmm14, %xmm0       /* a */
    mulsd   %xmm0, %xmm0        /* a*rho0  (but we have a in xmm0, need rho0 in xmm0) */
    /* Oops: we overwrote rho0. Let's redo carefully. */

    /* Reload s0 and s data since we clobbered some registers */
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
    movapd  %xmm14, %xmm1
    mulsd   %xmm0, %xmm1        /* a*rho0 */
    movapd  %xmm15, %xmm2
    mulsd   %xmm5, %xmm2        /* b*rho */
    addsd   %xmm2, %xmm1        /* U_rho */
    movapd  %xmm1, %xmm0        /* keep U_rho in xmm0 */

    /* U_mx = a*rho0*vx0 + b*rho*vx */
    movapd  %xmm14, %xmm1
    mulsd   8(%r10), %xmm1      /* a*rho0*vx0  (since xmm1 = a, multiply by vx0) */
    /* Wait, we already multiplied a*rho0 into xmm1; need fresh. */
    /* Let's do it cleanly: */
    movapd  %xmm14, %xmm1
    mulsd   8(%r10), %xmm1      /* a*vx0 */
    mulsd   (%r10), %xmm1       /* a*rho0*vx0 */
    movapd  %xmm15, %xmm2
    mulsd   8(%r11), %xmm2      /* b*vx */
    mulsd   (%r11), %xmm2       /* b*rho*vx */
    addsd   %xmm2, %xmm1        /* U_mx */
    movapd  %xmm1, %xmm1        /* keep? but we need it for later */

    /* U_my = a*rho0*vy0 + b*rho*vy */
    movapd  %xmm14, %xmm1
    mulsd   16(%r10), %xmm1     /* a*vy0 */
    mulsd   (%r10), %xmm1       /* a*rho0*vy0 */
    movapd  %xmm15, %xmm2
    mulsd   16(%r11), %xmm2     /* b*vy */
    mulsd   (%r11), %xmm2       /* b*rho*vy */
    addsd   %xmm2, %xmm1        /* U_my */
    movapd  %xmm1, %xmm1

    /* U_mz = a*rho0*vz0 + b*rho*vz */
    movapd  %xmm14, %xmm1
    mulsd   24(%r10), %xmm1     /* a*vz0 */
    mulsd   (%r10), %xmm1       /* a*rho0*vz0 */
    movapd  %xmm15, %xmm2
    mulsd   24(%r11), %xmm2     /* b*vz */
    mulsd   (%r11), %xmm2       /* b*rho*vz */
    addsd   %xmm2, %xmm1        /* U_mz */
    movapd  %xmm1, %xmm1

    /* U_E = a*rho0*E0 + b*rho*E */
    movapd  %xmm14, %xmm1
    mulsd   32(%r10), %xmm1     /* a*E0 */
    mulsd   (%r10), %xmm1       /* a*rho0*E0 */
    movapd  %xmm15, %xmm2
    mulsd   32(%r11), %xmm2     /* b*E */
    mulsd   (%r11), %xmm2       /* b*rho*E */
    addsd   %xmm2, %xmm1        /* U_E */
    movapd  %xmm1, %xmm1

    /* But we clobbered U_mx, U_my, U_mz, U_E with the same pattern. 
       This is wrong.  We need to store intermediate results. */

    /* Let's redo everything properly using separate registers for each component. */

    /* Reload base values again for clarity */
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

    /* U_rho = a*rho0 + b*rho  -> store in xmm0 */
    movapd  %xmm14, %xmm1
    mulsd   %xmm0, %xmm1        /* a*rho0 */
    movapd  %xmm15, %xmm2
    mulsd   %xmm5, %xmm2        /* b*rho */
    addsd   %xmm2, %xmm1        /* a*rho0 + b*rho */
    movapd  %xmm1, %xmm0        /* U_rho in xmm0 */

    /* U_mx = a*rho0*vx0 + b*rho*vx -> store in xmm1 */
    mulsd   %xmm14, %xmm1       /* a*vx0 */
    mulsd   (%r10), %xmm1       /* a*rho0*vx0 */  // but xmm1 had vx0, we clobbered it. Let's fix.
    /* Actually need to be careful. Let's do it step by step fresh. */

    /* Redo with careful register usage */
    movapd  %xmm14, %xmm0
    mulsd   (%r10), %xmm0       /* a*rho0 */
    movapd  %xmm15, %xmm1
    mulsd   (%r11), %xmm1       /* b*rho */
    addsd   %xmm1, %xmm0        /* U_rho */
    /* Don't overwrite xmm0 yet; we'll need it later. Let's store U_rho on stack */
    movsd   %xmm0, -8(%rsp)

    /* U_mx */
    movapd  %xmm14, %xmm0
    mulsd   8(%r10), %xmm0      /* a*vx0 */
    mulsd   (%r10), %xmm0       /* a*rho0*vx0 */
    movapd  %xmm15, %xmm1
    mulsd   8(%r11), %xmm1      /* b*vx */
    mulsd   (%r11), %xmm1       /* b*rho*vx */
    addsd   %xmm1, %xmm0        /* U_mx */
    movsd   %xmm0, -16(%rsp)

    /* U_my */
    movapd  %xmm14, %xmm0
    mulsd   16(%r10), %xmm0     /* a*vy0 */
    mulsd   (%r10), %xmm0       /* a*rho0*vy0 */
    movapd  %xmm15, %xmm1
    mulsd   16(%r11), %xmm1     /* b*vy */
    mulsd   (%r11), %xmm1       /* b*rho*vy */
    addsd   %xmm1, %xmm0        /* U_my */
    movsd   %xmm0, -24(%rsp)

    /* U_mz */
    movapd  %xmm14, %xmm0
    mulsd   24(%r10), %xmm0     /* a*vz0 */
    mulsd   (%r10), %xmm0       /* a*rho0*vz0 */
    movapd  %xmm15, %xmm1
    mulsd   24(%r11), %xmm1     /* b*vz */
    mulsd   (%r11), %xmm1       /* b*rho*vz */
    addsd   %xmm1, %xmm0        /* U_mz */
    movsd   %xmm0, -32(%rsp)

    /* U_E */
    movapd  %xmm14, %xmm0
    mulsd   32(%r10), %xmm0     /* a*E0 */
    mulsd   (%r10), %xmm0       /* a*rho0*E0 */
    movapd  %xmm15, %xmm1
    mulsd   32(%r11), %xmm1     /* b*E */
    mulsd   (%r11), %xmm1       /* b*rho*E */
    addsd   %xmm1, %xmm0        /* U_E */
    movsd   %xmm0, -40(%rsp)

    /* Now add theta*(-dF) for each component */
    /* Load flux differences and apply */
    movsd   (%r12), %xmm5       /* F_right[0] */
    movsd   -40(%r12), %xmm6    /* F_left[0] */
    subsd   %xmm6, %xmm5        /* dF[0] */
    mulsd   %xmm13, %xmm5       /* (dt/dx)*dF[0] */
    movsd   -8(%rsp), %xmm0     /* U_rho */
    subsd   %xmm5, %xmm0        /* U_rho -= theta*dF */
    movsd   %xmm0, -8(%rsp)

    movsd   8(%r12), %xmm5      /* F_right[1] */
    movsd   -32(%r12), %xmm6    /* F_left[1] */
    subsd   %xmm6, %xmm5        /* dF[1] */
    mulsd   %xmm13, %xmm5
    movsd   -16(%rsp), %xmm0    /* U_mx */
    subsd   %xmm5, %xmm0
    movsd   %xmm0, -16(%rsp)

    movsd   16(%r12), %xmm5     /* F_right[2] */
    movsd   -24(%r12), %xmm6    /* F_left[2] */
    subsd   %xmm6, %xmm5
    mulsd   %xmm13, %xmm5
    movsd   -24(%rsp), %xmm0    /* U_my */
    subsd   %xmm5, %xmm0
    movsd   %xmm0, -24(%rsp)

    movsd   24(%r12), %xmm5     /* F_right[3] */
    movsd   -16(%r12), %xmm6    /* F_left[3] */
    subsd   %xmm6, %xmm5
    mulsd   %xmm13, %xmm5
    movsd   -32(%rsp), %xmm0    /* U_mz */
    subsd   %xmm5, %xmm0
    movsd   %xmm0, -32(%rsp)

    movsd   32(%r12), %xmm5     /* F_right[4] */
    movsd   -8(%r12), %xmm6     /* F_left[4] */
    subsd   %xmm6, %xmm5
    mulsd   %xmm13, %xmm5
    movsd   -40(%rsp), %xmm0    /* U_E */
    subsd   %xmm5, %xmm0
    movsd   %xmm0, -40(%rsp)

    /* Now apply limits */
    /* rho+ = max(U_rho, smalldens) */
    movsd   -8(%rsp), %xmm0
    maxsd   %xmm11, %xmm0
    movsd   %xmm0, (%r11)       /* store rho+ */

    /* u+ = U_mx / rho+ */
    movsd   -16(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%r11)      /* store vx+ */

    /* u+ y */
    movsd   -24(%rsp), %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 16(%r11)

    /* u+ z */
    movsd   -32(%rsp), %xmm3
    divsd   %xmm0, %xmm3
    movsd   %xmm3, 24(%r11)

    /* q+ = max(smalle, U_E / rho+) */
    movsd   -40(%rsp), %xmm4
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
    movsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm5        /* 2*|u|^2 */
    mulsd   .Lhalf(%rip), %xmm5 /* 0.5*|u|^2 */

    /* e+ = max(smalle, q+ - k+) */
    movsd   32(%r11), %xmm4     /* q+ */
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

    .section .rodata
.Lhalf:
    .double 0.5

    .size spark_rkupdate, .-spark_rkupdate
