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
    sub     $64, %rsp           /* Space for U values */

    /* Compute dt/dx and store it */
    divsd   %xmm1, %xmm0        /* xmm0 = dt/dx */
    movapd  %xmm0, %xmm13       /* keep dt/dx in xmm13 */

    /* Keep constants in callee-saved registers */
    movapd  %xmm2, %xmm14       /* c1 */
    movapd  %xmm3, %xmm15       /* c2 */
    movapd  %xmm4, %xmm8        /* c3 (unused) */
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
    lea     (%rcx,%r9), %r12    /* flux + i*40 (left face base) */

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

    /* Compute U = a*U0 + b*Us for all 5 components */
    /* U_rho = a*rho0 + b*rho */
    movapd  %xmm14, %xmm1
    mulsd   %xmm0, %xmm1        /* a*rho0 */
    movapd  %xmm15, %xmm2
    mulsd   %xmm5, %xmm2        /* b*rho */
    addsd   %xmm2, %xmm1        /* U_rho */
    movsd   %xmm1, 0(%rsp)

    /* U_mx = a*rho0*vx0 + b*rho*vx */
    movapd  %xmm14, %xmm1
    mulsd   8(%r10), %xmm1      /* a*vx0 */
    mulsd   (%r10), %xmm1       /* a*rho0*vx0 */
    movapd  %xmm15, %xmm2
    mulsd   8(%r11), %xmm2      /* b*vx */
    mulsd   (%r11), %xmm2       /* b*rho*vx */
    addsd   %xmm2, %xmm1        /* U_mx */
    movsd   %xmm1, 8(%rsp)

    /* U_my = a*rho0*vy0 + b*rho*vy */
    movapd  %xmm14, %xmm1
    mulsd   16(%r10), %xmm1     /* a*vy0 */
    mulsd   (%r10), %xmm1       /* a*rho0*vy0 */
    movapd  %xmm15, %xmm2
    mulsd   16(%r11), %xmm2     /* b*vy */
    mulsd   (%r11), %xmm2       /* b*rho*vy */
    addsd   %xmm2, %xmm1        /* U_my */
    movsd   %xmm1, 16(%rsp)

    /* U_mz = a*rho0*vz0 + b*rho*vz */
    movapd  %xmm14, %xmm1
    mulsd   24(%r10), %xmm1     /* a*vz0 */
    mulsd   (%r10), %xmm1       /* a*rho0*vz0 */
    movapd  %xmm15, %xmm2
    mulsd   24(%r11), %xmm2     /* b*vz */
    mulsd   (%r11), %xmm2       /* b*rho*vz */
    addsd   %xmm2, %xmm1        /* U_mz */
    movsd   %xmm1, 24(%rsp)

    /* U_E = a*rho0*E0 + b*rho*E */
    movapd  %xmm14, %xmm1
    mulsd   32(%r10), %xmm1     /* a*E0 */
    mulsd   (%r10), %xmm1       /* a*rho0*E0 */
    movapd  %xmm15, %xmm2
    mulsd   32(%r11), %xmm2     /* b*E */
    mulsd   (%r11), %xmm2       /* b*rho*E */
    addsd   %xmm2, %xmm1        /* U_E */
    movsd   %xmm1, 32(%rsp)

    /* Add theta*(-dF): U -= (dt/dx) * (F_right - F_left) */
    /* Components 0-4 */
    movsd   40(%r12), %xmm5     /* F_right[0] */
    movsd   0(%r12), %xmm6      /* F_left[0] */
    subsd   %xmm6, %xmm5        /* dF[0] */
    mulsd   %xmm13, %xmm5       /* (dt/dx)*dF[0] */
    movsd   0(%rsp), %xmm0
    subsd   %xmm5, %xmm0
    movsd   %xmm0, 0(%rsp)

    movsd   48(%r12), %xmm5     /* F_right[1] */
    movsd   8(%r12), %xmm6      /* F_left[1] */
    subsd   %xmm6, %xmm5
    mulsd   %xmm13, %xmm5
    movsd   8(%rsp), %xmm0
    subsd   %xmm5, %xmm0
    movsd   %xmm0, 8(%rsp)

    movsd   56(%r12), %xmm5     /* F_right[2] */
    movsd   16(%r12), %xmm6     /* F_left[2] */
    subsd   %xmm6, %xmm5
    mulsd   %xmm13, %xmm5
    movsd   16(%rsp), %xmm0
    subsd   %xmm5, %xmm0
    movsd   %xmm0, 16(%rsp)

    movsd   64(%r12), %xmm5     /* F_right[3] */
    movsd   24(%r12), %xmm6     /* F_left[3] */
    subsd   %xmm6, %xmm5
    mulsd   %xmm13, %xmm5
    movsd   24(%rsp), %xmm0
    subsd   %xmm5, %xmm0
    movsd   %xmm0, 24(%rsp)

    movsd   72(%r12), %xmm5     /* F_right[4] */
    movsd   32(%r12), %xmm6     /* F_left[4] */
    subsd   %xmm6, %xmm5
    mulsd   %xmm13, %xmm5
    movsd   32(%rsp), %xmm0
    subsd   %xmm5, %xmm0
    movsd   %xmm0, 32(%rsp)

    /* Apply limits and compute outputs */
    /* rho+ = max(U_rho, smalldens) */
    movsd   0(%rsp), %xmm0
    maxsd   %xmm11, %xmm0
    movsd   %xmm0, 0(%r11)      /* store rho+ */

    /* u+ = U_mx / rho+ */
    movsd   8(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%r11)

    /* u+ y */
    movsd   16(%rsp), %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 16(%r11)

    /* u+ z */
    movsd   24(%rsp), %xmm3
    divsd   %xmm0, %xmm3
    movsd   %xmm3, 24(%r11)

    /* q+ = max(smalle, U_E / rho+) */
    movsd   32(%rsp), %xmm4
    divsd   %xmm0, %xmm4
    maxsd   %xmm12, %xmm4
    movsd   %xmm4, 32(%r11)

    /* k+ = 0.5 * (vx^2 + vy^2 + vz^2) */
    movsd   8(%r11), %xmm5
    mulsd   %xmm5, %xmm5        /* vx^2 */
    movsd   16(%r11), %xmm6
    mulsd   %xmm6, %xmm6        /* vy^2 */
    addsd   %xmm6, %xmm5
    movsd   24(%r11), %xmm7
    mulsd   %xmm7, %xmm7        /* vz^2 */
    addsd   %xmm7, %xmm5        /* |u|^2 */
    movsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm5        /* 2*|u|^2 */
    movsd   .Lhalf(%rip), %xmm6
    mulsd   %xmm6, %xmm5        /* 0.5*|u|^2 */

    /* e+ = max(smalle, q+ - k+) */
    movsd   32(%r11), %xmm4     /* q+ */
    subsd   %xmm5, %xmm4
    maxsd   %xmm12, %xmm4
    movsd   %xmm4, 40(%r11)

    inc     %rax
    jmp     .Lloop

.Lend:
    add     $64, %rsp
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
