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

    /* Precompute theta = c * dt / dx (we'll use c1, c2, c3 per cell) */
    /* We'll keep dt_dx = xmm0 in xmm13 */
    movapd  %xmm0, %xmm13

    /* Precompute constants */
    movapd  %xmm2, %xmm14       /* c1 */
    movapd  %xmm3, %xmm15       /* c2 */
    /* Keep c3 in xmm8 */
    movapd  %xmm4, %xmm8

    /* Loop counter */
    xor     %rax, %rax          /* i = 0 */

.Lloop:
    cmp     %rdi, %rax
    jae     .Lend

    /* Compute pointer offsets */
    /* s0 + i*6*8 = rsi + i*48 */
    mov     %rax, %r8
    imul    $48, %r8, %r8
    lea     (%rsi,%r8), %r10    /* s0 + i*48 */
    lea     (%rdx,%r8), %r11    /* s + i*48 */

    /* flux indices: face i and i+1 */
    mov     %rax, %r9
    imul    $40, %r9, %r9       /* i*40 */
    lea     (%rcx,%r9), %r12    /* flux + i*40 */
    add     $40, %r12           /* flux + (i+1)*40 = right face */

    /* Load s0 density, velocities, energy */
    movapd  (%r10), %xmm0       /* [rho0, vx0, vy0, vz0] (first 4) */
    movsd   32(%r10), %xmm1     /* E0 (total energy) */

    /* Load s current values */
    movapd  (%r11), %xmm2       /* [rho, vx, vy, vz] (first 4) */
    movsd   32(%r11), %xmm3     /* E */

    /* Load fluxes */
    movapd  (%r12), %xmm4       /* right face fluxes */
    movapd  -40(%r12), %xmm5    /* left face fluxes */

    /* Compute dF = (F_right - F_left) / dx */
    subpd   %xmm5, %xmm4        /* F_right - F_left for first 4 */
    divpd   %xmm1, %xmm4        /* /dx */

    /* Compute theta * (-dF) for first 4 */
    mulsd   %xmm13, %xmm4       /* multiply first element by dt/dx */
    /* but we need to scale all 4 components */
    /* Better approach: broadcast dt/dx to 4 doubles */
    movapd  %xmm13, %xmm6
    unpcklpd %xmm6, %xmm6
    unpcklpd %xmm6, %xmm6       /* duplicate to all 4 lanes */
    mulpd   %xmm6, %xmm4

    /* Now we have theta*(-dF) in xmm4 for [mass, mx, my, mz] */

    /* Build U = a*U0 + b*Us + theta*(-dF) for first 4 */
    /* U0 = [rho0, rho0*vx0, rho0*vy0, rho0*vz0] */
    /* Us = [rho, rho*vx, rho*vy, rho*vz] */

    /* First compute rho0 * velocities */
    movapd  %xmm0, %xmm6        /* copy rho0, vx0, vy0, vz0 */
    /* For each component: multiply rho0 with velocity */
    /* We'll do it component-wise */
    movsd   %xmm0, %xmm7        /* rho0 */
    movapd  %xmm0, %xmm9        /* copy */
    /* vx0 = element 1, vy0 = element 2, vz0 = element 3 */
    movsd   8(%r10), %xmm10     /* vx0 */
    mulsd   %xmm7, %xmm10       /* rho0*vx0 */
    movsd   16(%r10), %xmm11    /* vy0 */
    mulsd   %xmm7, %xmm11       /* rho0*vy0 */
    movsd   24(%r10), %xmm12    /* vz0 */
    mulsd   %xmm7, %xmm12       /* rho0*vz0 */

    /* Build U0 = [rho0, rho0*vx0, rho0*vy0, rho0*vz0] */
    movapd  %xmm0, %xmm6        /* rho0 */
    punpcklqdq %xmm10, %xmm6    /* [rho0, rho0*vx0] */
    movapd  %xmm11, %xmm7
    punpcklqdq %xmm12, %xmm7    /* [rho0*vy0, rho0*vz0] */

    /* Similarly for Us */
    movsd   %xmm2, %xmm7        /* rho */
    movsd   8(%r11), %xmm10     /* vx */
    mulsd   %xmm7, %xmm10
    movsd   16(%r11), %xmm11    /* vy */
    mulsd   %xmm7, %xmm11
    movsd   24(%r11), %xmm12    /* vz */
    mulsd   %xmm7, %xmm12

    /* Build Us = [rho, rho*vx, rho*vy, rho*vz] */
    movapd  %xmm2, %xmm8        /* rho */
    punpcklqdq %xmm10, %xmm8    /* [rho, rho*vx] */
    movapd  %xmm11, %xmm9
    punpcklqdq %xmm12, %xmm9    /* [rho*vy, rho*vz] */

    /* Compute a*U0 */
    movapd  %xmm14, %xmm0       /* broadcast c1 */
    shufpd  $0, %xmm0, %xmm0    /* [c1, c1] */
    mulpd   %xmm0, %xmm6
    mulpd   %xmm0, %xmm7

    /* Compute b*Us */
    movapd  %xmm15, %xmm0       /* broadcast c2 */
    shufpd  $0, %xmm0, %xmm0
    mulpd   %xmm0, %xmm8
    mulpd   %xmm0, %xmm9

    /* Add them and theta*(-dF) */
    addpd   %xmm8, %xmm6
    addpd   %xmm9, %xmm7
    addpd   %xmm4, %xmm6
    /* xmm4 has theta*(-dF) in first 4, but we packed differently */
    /* Actually we need to reorder: theta*(-dF) is [mass, mx, my, mz] */
    /* We'll have to recombine */
    /* For simplicity, we'll compute the first four components sequentially */

    /* Since we have a packed representation, easier to do scalar-ish */
    /* Let's redo with scalar loops for clarity */

    /* We'll store U vector in memory */
    sub     $96, %rsp           /* temporary storage */
    movapd  %xmm6, (%rsp)
    movapd  %xmm7, 16(%rsp)

    /* Now handle energy component (5th): */
    /* Calculate for r=0: rho0 * E0 (total energy per unit mass * density) */
    movsd   (%r10), %xmm0       /* rho0 */
    mulsd   32(%r10), %xmm0     /* rho0 * E0 */
    /* r=s: rho * E */
    movsd   (%r11), %xmm1
    mulsd   32(%r11), %xmm1

    /* Flux energy difference */
    movsd   32(%r12), %xmm2     /* F_right_E */
    movsd   -8(%r12), %xmm3     /* F_left_E (offset 32 in left face) */
    subsd   %xmm3, %xmm2        /* dF_E */
    divsd   %xmm1, %xmm2        /* /dx */
    mulsd   %xmm13, %xmm2       /* theta * dF_E */

    /* U_E = a*rho0*E0 + b*rho*E + theta*(-dF_E) */
    mulsd   %xmm14, %xmm0       /* a*rho0*E0 */
    mulsd   %xmm15, %xmm1       /* b*rho*E */
    subsd   %xmm2, %xmm0        /* -theta*dF_E added (actually theta * (-dF)) */
    addsd   %xmm1, %xmm0        /* U_E */

    /* Now we have U = [rho~, mx~, my~, mz~, E~] in (%rsp) and xmm0 for E~ */
    /* Apply limiter */

    /* rho+ = max(rho~, smalldens) */
    movsd   (%rsp), %xmm1       /* rho~ */
    maxsd   %xmm5, %xmm1        /* smalldens */
    movsd   %xmm1, (%r11)       /* store rho+ */

    /* u+ = m~ / rho+ */
    movsd   8(%rsp), %xmm2      /* mx~ */
    divsd   %xmm1, %xmm2
    movsd   %xmm2, 8(%r11)      /* store vx+ */

    movsd   16(%rsp), %xmm2     /* my~ */
    divsd   %xmm1, %xmm2
    movsd   %xmm2, 16(%r11)

    movsd   24(%rsp), %xmm2     /* mz~ */
    divsd   %xmm1, %xmm2
    movsd   %xmm2, 24(%r11)

    /* q+ = max(e_min, E~ / rho+) */
    divsd   %xmm1, %xmm0        /* E~/rho+ */
    maxsd   %xmm6, %xmm0        /* smalle */
    movsd   %xmm0, 32(%r11)     /* store q+ */

    /* k+ = (1/2)|u+|^2 */
    movsd   8(%r11), %xmm1      /* vx */
    mulsd   %xmm1, %xmm1        /* vx^2 */
    movsd   16(%r11), %xmm2     /* vy */
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%r11), %xmm2     /* vz */
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   $0.5, %xmm1, %xmm1  /* (1/2)*|u|^2 */

    /* e+ = max(e_min, q+ - k+) */
    subsd   %xmm1, %xmm0        /* q+ - k+ */
    maxsd   %xmm6, %xmm0        /* smalle */
    movsd   %xmm0, 40(%r11)     /* store e+ */

    add     $96, %rsp           /* free temp */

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
