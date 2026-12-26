/* x86-64 assembly implementation of ni_faceflux function */
.text
.globl ni_faceflux
.p2align 4

ni_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $1024, %rsp

    /* Parameters (System V x86-64 calling convention):
       rdi = n
       rsi = q
       rdx = shock
       rcx = hybrid
       xmm0 = tiny
       xmm1 = smalldens
       xmm2 = smallpres
       xmm3 = cvisc
       r8 = flux
    */

    mov     %rdi, %r12           /* r12 = n */
    mov     %rsi, %r13           /* r13 = q */
    mov     %rdx, %r14           /* r14 = shock */
    movzbl  %cl, %r15d           /* r15d = hybrid (0 or 1) */
    mov     %r8, %rbx            /* rbx = flux */

    /* Save parameters on stack */
    movsd   %xmm0, -8(%rbp)      /* tiny */
    movsd   %xmm1, -16(%rbp)     /* smalldens */
    movsd   %xmm2, -24(%rbp)     /* smallpres */
    movsd   %xmm3, -32(%rbp)     /* cvisc */

    /* Stack layout:
       -8: tiny, -16: smalldens, -24: smallpres, -32: cvisc
       -40 to -360: flat coefficients for c=-3..n+2 (9 values * 8 bytes each)
       Rest for temp storage
    */

    /* Step 1: Compute flattening coefficients for c = -1 to n */
    mov     $-1, %r10            /* c = -1 */

.flat_loop:
    cmp     %r12, %r10
    jg      .flat_done

    /* Calculate cell index offsets: cell c has index c+3 */
    mov     %r10, %rax
    add     $3, %rax             /* index c */
    mov     %r10, %rcx
    add     $2, %rcx             /* index c-1 */
    mov     %r10, %rdx
    add     $4, %rdx             /* index c+1 */
    mov     %r10, %rsi
    add     $5, %rsi             /* index c+2 */
    mov     %r10, %rdi
    add     $1, %rdi             /* index c-2 */

    /* Get pressures: p[c-1], p[c], p[c+1], p[c+2], p[c-2] */
    /* Each cell: offset = index*56, pressure at offset 32 */
    
    mov     %rcx, %r8
    imul    $56, %r8             /* c-1 index * 56 */
    movsd   32(%r13, %r8), %xmm4  /* p[c-1] */

    mov     %rax, %r8
    imul    $56, %r8             /* c index * 56 */
    movsd   32(%r13, %r8), %xmm5  /* p[c] */

    mov     %rdx, %r8
    imul    $56, %r8             /* c+1 index * 56 */
    movsd   32(%r13, %r8), %xmm6  /* p[c+1] */

    mov     %rsi, %r8
    imul    $56, %r8             /* c+2 index * 56 */
    movsd   32(%r13, %r8), %xmm7  /* p[c+2] */

    mov     %rdi, %r8
    imul    $56, %r8             /* c-2 index * 56 */
    movsd   32(%r13, %r8), %xmm8  /* p[c-2] */

    /* d1 = |p[c+1] - p[c-1]| */
    movsd   %xmm6, %xmm9
    subsd   %xmm4, %xmm9
    andpd   .LC_abs_mask(%rip), %xmm9

    /* d2 = |p[c+2] - p[c-2]| */
    movsd   %xmm7, %xmm10
    subsd   %xmm8, %xmm10
    andpd   .LC_abs_mask(%rip), %xmm10

    /* b = d1 / max(d2, 1e-99) */
    movsd   .LC_1e_99(%rip), %xmm11
    maxsd   %xmm11, %xmm10
    movsd   %xmm9, %xmm11
    divsd   %xmm10, %xmm11       /* b */

    /* z = d1 / (gamma[c] * p[c]) */
    mov     %rax, %r8
    imul    $56, %r8
    movsd   40(%r13, %r8), %xmm12 /* gamma[c] */
    movsd   %xmm12, %xmm13
    mulsd   %xmm5, %xmm13        /* gamma*p */
    movsd   %xmm9, %xmm14
    divsd   %xmm13, %xmm14       /* z */

    /* a = max(0, min(1, (0.85-b)/0.10)) */
    movsd   .LC_085(%rip), %xmm15
    subsd   %xmm11, %xmm15       /* 0.85 - b */
    divsd   .LC_010(%rip), %xmm15 /* / 0.10 */
    xorpd   %xmm10, %xmm10
    maxsd   %xmm10, %xmm15       /* max(0, ...) */
    minsd   .LC_1(%rip), %xmm15  /* min(1, ...) - a in xmm15 */

    /* g = 1 */
    movsd   .LC_1(%rip), %xmm13

    /* if u[c+1] < u[c]: g = max(a, min(1, (0.75-z)/0.50)) */
    mov     %rcx, %r8
    imul    $56, %r8
    movsd   8(%r13, %r8), %xmm4  /* u[c-1] */

    mov     %rax, %r8
    imul    $56, %r8
    movsd   8(%r13, %r8), %xmm10 /* u[c] */

    mov     %rdx, %r8
    imul    $56, %r8
    movsd   8(%r13, %r8), %xmm11 /* u[c+1] */

    ucomisd %xmm10, %xmm11
    jae     .flat_g_done

    /* (0.75 - z) / 0.50 */
    movsd   .LC_075(%rip), %xmm4
    subsd   %xmm14, %xmm4
    divsd   .LC_050(%rip), %xmm4
    minsd   .LC_1(%rip), %xmm4
    maxsd   %xmm15, %xmm4
    movsd   %xmm4, %xmm13

.flat_g_done:
    /* flat[c] = min(1, g) */
    minsd   .LC_1(%rip), %xmm13

    /* Store flat[c] at -40 + (c+3)*8 */
    mov     %r10, %r8
    add     $3, %r8
    movsd   %xmm13, -40(%rbp, %r8, 8)

    inc     %r10
    jmp     .flat_loop

.flat_done:
    /* Step 2: Compute face states using WENO5 reconstruction
       This is a complex step involving 7 variables per cell.
       We'll compute left and right states for each face.
    */

    /* For face f from 0 to n, compute states */
    mov     $0, %r10             /* f = 0 */

.face_loop:
    cmp     %r12, %r10
    jge     .face_done

    /* For each variable k = 0..6 */
    mov     $0, %r11             /* k = 0 */

.var_loop:
    cmp     $7, %r11
    jge     .var_loop_done

    /* Get s0, s1, s2, s3, s4 from cells (f-2)...(f+2) */
    /* Cell f-2: index = f+1, offset = (f+1)*56 + k*8 */
    mov     %r10, %rax
    add     $1, %rax
    imul    $56, %rax
    add     %r11, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm4  /* s0 */

    mov     %r10, %rax
    add     $2, %rax
    imul    $56, %rax
    add     %r11, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm5  /* s1 */

    mov     %r10, %rax
    add     $3, %rax
    imul    $56, %rax
    add     %r11, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm6  /* s2 */

    mov     %r10, %rax
    add     $4, %rax
    imul    $56, %rax
    add     %r11, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm7  /* s3 */

    mov     %r10, %rax
    add     $5, %rax
    imul    $56, %rax
    add     %r11, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm8  /* s4 */

    /* WENO5 smoothness indicators */
    /* b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2 */
    movsd   %xmm4, %xmm9
    subsd   %xmm5, %xmm9
    subsd   %xmm5, %xmm9
    addsd   %xmm6, %xmm9          /* s0-2*s1+s2 */
    mulsd   %xmm9, %xmm9           /* (s0-2*s1+s2)^2 */
    mulsd   .LC_13_12(%rip), %xmm9

    movsd   %xmm4, %xmm10
    subsd   %xmm5, %xmm10
    subsd   %xmm5, %xmm10
    subsd   %xmm5, %xmm10
    addsd   %xmm6, %xmm10
    addsd   %xmm6, %xmm10
    addsd   %xmm6, %xmm10         /* s0-4*s1+3*s2 */
    mulsd   %xmm10, %xmm10
    mulsd   .LC_025(%rip), %xmm10
    addsd   %xmm10, %xmm9         /* b1 */
    movsd   %xmm9, -200(%rbp)

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2 */
    movsd   %xmm5, %xmm9
    subsd   %xmm6, %xmm9
    subsd   %xmm6, %xmm9
    addsd   %xmm7, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .LC_13_12(%rip), %xmm9

    movsd   %xmm5, %xmm10
    subsd   %xmm7, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   .LC_025(%rip), %xmm10
    addsd   %xmm10, %xmm9         /* b2 */
    movsd   %xmm9, -208(%rbp)

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2 */
    movsd   %xmm6, %xmm9
    subsd   %xmm7, %xmm9
    subsd   %xmm7, %xmm9
    addsd   %xmm8, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .LC_13_12(%rip), %xmm9

    movsd   %xmm6, %xmm10
    addsd   %xmm6, %xmm10
    addsd   %xmm6, %xmm10
    subsd   %xmm7, %xmm10
    subsd   %xmm7, %xmm10
    subsd   %xmm7, %xmm10
    subsd   %xmm7, %xmm10
    addsd   %xmm8, %xmm10         /* 3*s2-4*s3+s4 */
    mulsd   %xmm10, %xmm10
    mulsd   .LC_025(%rip), %xmm10
    addsd   %xmm10, %xmm9         /* b3 */
    movsd   %xmm9, -216(%rbp)

    /* Right stencil: R1, R2, R3 */
    /* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   %xmm4, %xmm0
    addsd   %xmm4, %xmm0          /* 2*s0 */
    movsd   %xmm5, %xmm1
    mulsd   .LC_7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm6, %xmm1
    mulsd   .LC_11(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .LC_6(%rip), %xmm0    /* R1 */

    /* R2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd   %xmm5, %xmm1
    xorpd   %xmm1, %xmm1
    subsd   %xmm5, %xmm1
    movsd   %xmm6, %xmm2
    mulsd   .LC_5(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    divsd   .LC_6(%rip), %xmm1    /* R2 */

    /* R3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   %xmm6, %xmm2
    addsd   %xmm6, %xmm2
    movsd   %xmm7, %xmm3
    mulsd   .LC_5(%rip), %xmm3
    addsd   %xmm3, %xmm2
    subsd   %xmm8, %xmm2
    divsd   .LC_6(%rip), %xmm2    /* R3 */

    /* Left stencil: L1, L2, L3 */
    /* L1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd   %xmm4, %xmm9
    xorpd   %xmm9, %xmm9
    subsd   %xmm4, %xmm9
    movsd   %xmm5, %xmm10
    mulsd   .LC_5(%rip), %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm9
    divsd   .LC_6(%rip), %xmm9    /* L1 */

    /* L2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   %xmm5, %xmm10
    addsd   %xmm10, %xmm10
    movsd   %xmm6, %xmm11
    mulsd   .LC_5(%rip), %xmm11
    addsd   %xmm11, %xmm10
    subsd   %xmm7, %xmm10
    divsd   .LC_6(%rip), %xmm10   /* L2 */

    /* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   %xmm6, %xmm11
    mulsd   .LC_11(%rip), %xmm11
    movsd   %xmm7, %xmm12
    mulsd   .LC_7(%rip), %xmm12
    subsd   %xmm12, %xmm11
    movsd   %xmm8, %xmm12
    addsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm11
    divsd   .LC_6(%rip), %xmm11   /* L3 */

    /* Compute WENO weights */
    movsd   -200(%rbp), %xmm12    /* b1 */
    movsd   -208(%rbp), %xmm13    /* b2 */
    movsd   -216(%rbp), %xmm14    /* b3 */

    /* tau = |b1 - b3| */
    movsd   %xmm12, %xmm15
    subsd   %xmm14, %xmm15
    andpd   .LC_abs_mask(%rip), %xmm15

    /* Right weights: wk = (0.1, 0.6, 0.3)_k * (1 + tau/(bk+1e-36)) */
    /* c1 = 1 + tau/(b1+1e-36) */
    movsd   %xmm12, %xmm3
    addsd   .LC_1e_36(%rip), %xmm3
    movsd   %xmm15, %xmm4
    divsd   %xmm3, %xmm4
    addsd   .LC_1(%rip), %xmm4    /* c1 */

    /* c2 = 1 + tau/(b2+1e-36) */
    movsd   %xmm13, %xmm3
    addsd   .LC_1e_36(%rip), %xmm3
    movsd   %xmm15, %xmm5
    divsd   %xmm3, %xmm5
    addsd   .LC_1(%rip), %xmm5    /* c2 */

    /* c3 = 1 + tau/(b3+1e-36) */
    movsd   %xmm14, %xmm3
    addsd   .LC_1e_36(%rip), %xmm3
    movsd   %xmm15, %xmm12
    divsd   %xmm3, %xmm12
    addsd   .LC_1(%rip), %xmm12   /* c3 */

    /* w1 = 0.1*c1, w2 = 0.6*c2, w3 = 0.3*c3 */
    movsd   %xmm4, %xmm3
    mulsd   .LC_01(%rip), %xmm3
    movsd   %xmm5, %xmm13
    mulsd   .LC_06(%rip), %xmm13
    movsd   %xmm12, %xmm14
    mulsd   .LC_03(%rip), %xmm14

    /* sum = w1 + w2 + w3 */
    movsd   %xmm3, %xmm7
    addsd   %xmm13, %xmm7
    addsd   %xmm14, %xmm7

    /* right = (w1*R1 + w2*R2 + w3*R3) / sum */
    movsd   %xmm3, %xmm8
    mulsd   %xmm0, %xmm8
    movsd   %xmm13, %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm14, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm8
    divsd   %xmm7, %xmm8          /* right */

    /* For left: wk = (0.3, 0.6, 0.1)_k * ck */
    movsd   %xmm4, %xmm3
    mulsd   .LC_03(%rip), %xmm3
    movsd   %xmm5, %xmm13
    mulsd   .LC_06(%rip), %xmm13
    movsd   %xmm12, %xmm14
    mulsd   .LC_01(%rip), %xmm14

    /* sum = w1 + w2 + w3 */
    movsd   %xmm3, %xmm7
    addsd   %xmm13, %xmm7
    addsd   %xmm14, %xmm7

    /* left = (w1*L1 + w2*L2 + w3*L3) / sum */
    movsd   %xmm3, %xmm11
    mulsd   %xmm9, %xmm11
    movsd   %xmm13, %xmm12
    mulsd   %xmm10, %xmm12
    addsd   %xmm12, %xmm11
    movsd   %xmm14, %xmm3
    mulsd   %xmm11, %xmm3
    addsd   %xmm3, %xmm11
    divsd   %xmm7, %xmm11         /* left */

    /* Apply flattening */
    mov     %r10, %rax
    add     $3, %rax
    movsd   -40(%rbp, %rax, 8), %xmm12  /* flat[f] */

    movsd   %xmm8, %xmm13
    mulsd   %xmm12, %xmm13
    movsd   .LC_1(%rip), %xmm14
    subsd   %xmm12, %xmm14
    mulsd   %xmm6, %xmm14
    addsd   %xmm14, %xmm13        /* flat*r + (1-flat)*s2 for r */

    movsd   %xmm11, %xmm14
    mulsd   %xmm12, %xmm14
    movsd   .LC_1(%rip), %xmm15
    subsd   %xmm12, %xmm15
    mulsd   %xmm6, %xmm15
    addsd   %xmm15, %xmm14        /* flat*l + (1-flat)*s2 for l */

    /* Check monotonicity: if (r-s2)*(s2-l) <= 0 then l=s2, r=s2 */
    movsd   %xmm13, %xmm15
    subsd   %xmm6, %xmm15         /* r - s2 */
    movsd   %xmm6, %xmm0
    subsd   %xmm14, %xmm0         /* s2 - l */
    mulsd   %xmm0, %xmm15
    ucomisd .LC_0(%rip), %xmm15
    ja      .monotonic_ok

    movsd   %xmm6, %xmm13
    movsd   %xmm6, %xmm14

.monotonic_ok:
    /* Enforce minimum values */
    mov     %r11, %rcx
    cmp     $0, %rcx
    jne     .not_rho_left
    
    /* For density (k=0): enforce smalldens minimum */
    movsd   -16(%rbp), %xmm0
    maxsd   %xmm0, %xmm14
    movsd   %xmm14, %xmm14

.not_rho_left:
    cmp     $4, %rcx
    jne     .not_pres_left

    /* For pressure (k=4): enforce smallpres minimum */
    movsd   -24(%rbp), %xmm0
    maxsd   %xmm0, %xmm14
    movsd   %xmm14, %xmm14

.not_pres_left:
    cmp     $0, %rcx
    jne     .not_rho_right

    /* For density (k=0): enforce smalldens minimum */
    movsd   -16(%rbp), %xmm0
    maxsd   %xmm0, %xmm13
    movsd   %xmm13, %xmm13

.not_rho_right:
    cmp     $4, %rcx
    jne     .not_pres_right

    /* For pressure (k=4): enforce smallpres minimum */
    movsd   -24(%rbp), %xmm0
    maxsd   %xmm0, %xmm13
    movsd   %xmm13, %xmm13

.not_pres_right:
    /* Store left[f][k] and right[f][k] */
    mov     %r10, %rax
    imul    $7, %rax
    add     %r11, %rax
    imul    $8, %rax
    movsd   %xmm14, -512(%rbp, %rax)      /* left state */
    movsd   %xmm13, -512(%rbp, %rax, 2)   /* right state (offset by 7 cells) */

    inc     %r11
    jmp     .var_loop

.var_loop_done:
    inc     %r10
    jmp     .face_loop

.face_done:
    /* Step 3: Riemann solver - compute flux for each face */
    mov     $0, %r10             /* face counter f */

.riemann_loop:
    cmp     %r12, %r10
    jge     .riemann_done

    /* Get left state (right[f-1]) and right state (left[f]) */
    mov     %r10, %rax
    sub     $1, %rax
    imul    $7, %rax
    imul    $8, %rax
    lea     -512(%rbp, %rax), %r8  /* left state base */

    mov     %r10, %rax
    imul    $7, %rax
    imul    $8, %rax
    lea     -512(%rbp, %rax), %r9  /* right state base */

    /* Load left state */
    movsd   (%r8), %xmm4           /* rho_L */
    movsd   8(%r8), %xmm5          /* u_L */
    movsd   16(%r8), %xmm6         /* v_L */
    movsd   24(%r8), %xmm7         /* w_L */
    movsd   32(%r8), %xmm8         /* p_L */
    movsd   40(%r8), %xmm9         /* gamma_L */
    movsd   48(%r8), %xmm10        /* re_L */

    /* Load right state */
    movsd   (%r9), %xmm11          /* rho_R */
    movsd   8(%r9), %xmm12         /* u_R */
    movsd   16(%r9), %xmm13        /* v_R */
    movsd   24(%r9), %xmm14        /* w_R */
    movsd   32(%r9), %xmm15        /* p_R */

    /* Check for trivial case: if any state < tiny, use zero flux */
    movsd   -8(%rbp), %xmm0        /* tiny */
    ucomisd %xmm0, %xmm4
    jb      .zero_flux
    ucomisd %xmm0, %xmm11
    jb      .zero_flux
    ucomisd %xmm0, %xmm8
    jb      .zero_flux
    ucomisd %xmm0, %xmm15
    jb      .zero_flux

    /* Compute wave speeds */
    /* c_L = sqrt(gamma_L * p_L / rho_L) */
    movsd   %xmm9, %xmm0
    mulsd   %xmm8, %xmm0
    divsd   %xmm4, %xmm0
    sqrtsd  %xmm0, %xmm0           /* c_L */

    /* c_R = sqrt(gamma_R * p_R / rho_R) */
    movsd   40(%r9), %xmm1         /* gamma_R */
    movsd   %xmm1, %xmm2
    mulsd   %xmm15, %xmm2
    movsd   (%r9), %xmm3
    divsd   %xmm3, %xmm2
    sqrtsd  %xmm2, %xmm2           /* c_R */

    /* SL = min(u_L - c_L, u_R - c_R) */
    movsd   %xmm5, %xmm3
    subsd   %xmm0, %xmm3           /* u_L - c_L */
    movsd   %xmm12, %xmm14
    subsd   %xmm2, %xmm14          /* u_R - c_R */
    minsd   %xmm14, %xmm3          /* SL in xmm3 */

    /* SR = max(u_L + c_L, u_R + c_R) */
    movsd   %xmm5, %xmm13
    addsd   %xmm0, %xmm13          /* u_L + c_L */
    movsd   %xmm12, %xmm14
    addsd   %xmm2, %xmm14          /* u_R + c_R */
    maxsd   %xmm14, %xmm13         /* SR in xmm13 */

    /* Construct conservative variables U_L and U_R */
    /* U = (rho, rho*u, rho*v, rho*w, e) where e = 0.5*rho*(u^2+v^2+w^2) + re */
    
    /* U_L[0] = rho_L */
    movsd   %xmm4, -224(%rbp)
    /* U_L[1] = rho_L * u_L */
    movsd   %xmm4, %xmm14
    mulsd   %xmm5, %xmm14
    movsd   %xmm14, -216(%rbp)
    /* U_L[2] = rho_L * v_L */
    movsd   %xmm4, %xmm14
    mulsd   %xmm6, %xmm14
    movsd   %xmm14, -208(%rbp)
    /* U_L[3] = rho_L * w_L */
    movsd   %xmm4, %xmm14
    mulsd   %xmm7, %xmm14
    movsd   %xmm14, -200(%rbp)
    /* U_L[4] = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + re_L */
    movsd   %xmm5, %xmm14
    mulsd   %xmm5, %xmm14          /* u_L^2 */
    movsd   %xmm6, %xmm15
    mulsd   %xmm6, %xmm15          /* v_L^2 */
    addsd   %xmm15, %xmm14
    movsd   %xmm7, %xmm15
    mulsd   %xmm7, %xmm15          /* w_L^2 */
    addsd   %xmm15, %xmm14         /* u^2+v^2+w^2 */
    mulsd   %xmm4, %xmm14          /* rho*(u^2+v^2+w^2) */
    mulsd   .LC_05(%rip), %xmm14   /* 0.5*rho*(...) */
    addsd   %xmm10, %xmm14         /* + re_L */
    movsd   %xmm14, -192(%rbp)

    /* U_R[0] = rho_R */
    movsd   %xmm11, -160(%rbp)
    /* U_R[1] = rho_R * u_R */
    movsd   %xmm11, %xmm14
    mulsd   %xmm12, %xmm14
    movsd   %xmm14, -152(%rbp)
    /* U_R[2] = rho_R * v_R */
    movsd   %xmm11, %xmm14
    movsd   16(%r9), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, -144(%rbp)
    /* U_R[3] = rho_R * w_R */
    movsd   %xmm11, %xmm14
    movsd   24(%r9), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, -136(%rbp)
    /* U_R[4] = 0.5*rho_R*(u_R^2+v_R^2+w_R^2) + re_R */
    movsd   %xmm12, %xmm14
    mulsd   %xmm12, %xmm14
    movsd   16(%r9), %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movsd   24(%r9), %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm11, %xmm14
    mulsd   .LC_05(%rip), %xmm14
    movsd   48(%r9), %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm14, -128(%rbp)

    /* Compute F_L = U_L * u_L */
    movsd   -224(%rbp), %xmm14     /* U_L[0] */
    movsd   %xmm14, -112(%rbp)     /* F_L[0] = rho*u */
    mulsd   %xmm5, %xmm14
    movsd   %xmm14, -104(%rbp)     /* F_L[1] = rho*u^2 + p */
    movsd   -216(%rbp), %xmm14
    mulsd   %xmm5, %xmm14
    movsd   %xmm14, -96(%rbp)      /* F_L[2] = rho*u*v */
    movsd   -208(%rbp), %xmm14
    mulsd   %xmm5, %xmm14
    movsd   %xmm14, -88(%rbp)      /* F_L[3] = rho*u*w */
    movsd   -200(%rbp), %xmm14
    movsd   %xmm14, -80(%rbp)      /* F_L[4] = (e + p)*u */
    
    /* Add pressure to F_L[1] */
    movsd   -104(%rbp), %xmm14
    addsd   %xmm8, %xmm14
    movsd   %xmm14, -104(%rbp)

    /* Set F_L[4] = (U_L[4] + p_L)*u_L */
    movsd   -192(%rbp), %xmm14
    addsd   %xmm8, %xmm14
    mulsd   %xmm5, %xmm14
    movsd   %xmm14, -80(%rbp)

    /* Compute F_R = U_R * u_R */
    movsd   -160(%rbp), %xmm14     /* U_R[0] */
    movsd   %xmm14, -64(%rbp)      /* F_R[0] = rho*u */
    mulsd   %xmm12, %xmm14
    movsd   %xmm14, -56(%rbp)      /* F_R[1] = rho*u^2 + p */
    movsd   -152(%rbp), %xmm14
    mulsd   %xmm12, %xmm14
    movsd   %xmm14, -48(%rbp)      /* F_R[2] = rho*u*v */
    movsd   -144(%rbp), %xmm14
    mulsd   %xmm12, %xmm14
    movsd   %xmm14, -40(%rbp)      /* F_R[3] = rho*u*w */
    movsd   -136(%rbp), %xmm14
    movsd   %xmm14, -32(%rbp)      /* F_R[4] = (e + p)*u */

    /* Add pressure to F_R[1] */
    movsd   -56(%rbp), %xmm14
    addsd   %xmm15, %xmm14
    movsd   %xmm14, -56(%rbp)

    /* Set F_R[4] = (U_R[4] + p_R)*u_R */
    movsd   -128(%rbp), %xmm14
    movsd   32(%r9), %xmm15
    addsd   %xmm15, %xmm14
    movsd   8(%r9), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, -32(%rbp)

    /* Choose flux based on wave structure */
    xorpd   %xmm14, %xmm14
    ucomisd %xmm14, %xmm3
    ja      .use_fl

    ucomisd %xmm14, %xmm13
    jb      .use_fr

    /* Use HLL formula */
    jmp     .use_hll

.use_fl:
    /* F = F_L */
    mov     $0, %r11
.fl_copy_loop:
    cmp     $5, %r11
    jge     .flux_stored

    movsd   -112(%rbp, %r11, 8), %xmm0
    mov     %r10, %rax
    imul    $5, %rax
    add     %r11, %rax
    movsd   %xmm0, (%rbx, %rax, 8)

    inc     %r11
    jmp     .fl_copy_loop

.use_fr:
    /* F = F_R */
    mov     $0, %r11
.fr_copy_loop:
    cmp     $5, %r11
    jge     .flux_stored

    movsd   -64(%rbp, %r11, 8), %xmm0
    mov     %r10, %rax
    imul    $5, %rax
    add     %r11, %rax
    movsd   %xmm0, (%rbx, %rax, 8)

    inc     %r11
    jmp     .fr_copy_loop

.use_hll:
    /* F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L))/(SR - SL) */
    movsd   %xmm13, %xmm14
    subsd   %xmm3, %xmm14          /* SR - SL */

    mov     $0, %r11
.hll_flux_loop:
    cmp     $5, %r11
    jge     .flux_stored

    movsd   -112(%rbp, %r11, 8), %xmm0  /* F_L[i] */
    movsd   %xmm13, %xmm1
    mulsd   %xmm0, %xmm1           /* SR * F_L[i] */

    movsd   -64(%rbp, %r11, 8), %xmm0   /* F_R[i] */
    movsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2           /* SL * F_R[i] */
    subsd   %xmm2, %xmm1           /* SR*F_L - SL*F_R */

    movsd   -160(%rbp, %r11, 8), %xmm0  /* U_R[i] */
    movsd   -224(%rbp, %r11, 8), %xmm2  /* U_L[i] */
    subsd   %xmm2, %xmm0           /* U_R - U_L */
    movsd   %xmm13, %xmm2
    mulsd   %xmm3, %xmm2           /* SR * SL */
    mulsd   %xmm0, %xmm2           /* SR*SL*(U_R - U_L) */
    addsd   %xmm2, %xmm1           /* SR*F_L - SL*F_R + SR*SL*(U_R - U_L) */

    divsd   %xmm14, %xmm1          /* divide by SR - SL */

    mov     %r10, %rax
    imul    $5, %rax
    add     %r11, %rax
    movsd   %xmm1, (%rbx, %rax, 8)

    inc     %r11
    jmp     .hll_flux_loop

.zero_flux:
    mov     %r10, %rax
    imul    $5, %rax
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbx, %rax, 8)
    movsd   %xmm0, 8(%rbx, %rax, 8)
    movsd   %xmm0, 16(%rbx, %rax, 8)
    movsd   %xmm0, 24(%rbx, %rax, 8)
    movsd   %xmm0, 32(%rbx, %rax, 8)

.flux_stored:
    inc     %r10
    jmp     .riemann_loop

.riemann_done:
    /* Step 4: Artificial viscosity */
    cmp     $0, %r15d
    je      .viscosity_skip

    movsd   -32(%rbp), %xmm0
    ucomisd .LC_0(%rip), %xmm0
    je      .viscosity_skip

    mov     $0, %r10

.visc_loop:
    cmp     %r12, %r10
    jge     .viscosity_skip

    mov     %r10, %rax
    sub     $1, %rax
    add     $3, %rax
    imul    $56, %rax
    mov     %rax, %r8             /* cell A offset */

    mov     %r10, %rax
    add     $3, %rax
    imul    $56, %rax
    mov     %rax, %r9             /* cell B offset */

    /* Get u_A and u_B */
    movsd   8(%r13, %r8), %xmm1   /* u_A */
    movsd   8(%r13, %r9), %xmm2   /* u_B */

    /* nu = cvisc * max(u_A - u_B, 0) */
    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm3
    movsd   -32(%rbp), %xmm4
    mulsd   %xmm3, %xmm4          /* nu */

    /* Build conservative variables for cells A and B */
    movsd   (%r13, %r8), %xmm5    /* rho_A */
    movsd   8(%r13, %r8), %xmm6   /* u_A */
    movsd   16(%r13, %r8), %xmm7  /* v_A */
    movsd   24(%r13, %r8), %xmm8  /* w_A */
    movsd   48(%r13, %r8), %xmm9  /* re_A */

    /* C_A[0] = rho_A */
    movsd   %xmm5, -560(%rbp)
    /* C_A[1] = rho_A*u_A */
    movsd   %xmm5, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, -552(%rbp)
    /* C_A[2] = rho_A*v_A */
    movsd   %xmm5, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, -544(%rbp)
    /* C_A[3] = rho_A*w_A */
    movsd   %xmm5, %xmm0
    mulsd   %xmm8, %xmm0
    movsd   %xmm0, -536(%rbp)
    /* C_A[4] = 0.5*rho_A*(u_A^2+v_A^2+w_A^2) + re_A */
    movsd   %xmm6, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm7, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm8, %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm5, %xmm0
    mulsd   .LC_05(%rip), %xmm0
    addsd   %xmm9, %xmm0
    movsd   %xmm0, -528(%rbp)

    /* Similar for B */
    movsd   (%r13, %r9), %xmm5    /* rho_B */
    movsd   8(%r13, %r9), %xmm6   /* u_B */
    movsd   16(%r13, %r9), %xmm7  /* v_B */
    movsd   24(%r13, %r9), %xmm8  /* w_B */
    movsd   48(%r13, %r9), %xmm9  /* re_B */

    /* C_B[0] = rho_B */
    movsd   %xmm5, -512(%rbp)
    /* C_B[1] = rho_B*u_B */
    movsd   %xmm5, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, -504(%rbp)
    /* C_B[2] = rho_B*v_B */
    movsd   %xmm5, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, -496(%rbp)
    /* C_B[3] = rho_B*w_B */
    movsd   %xmm5, %xmm0
    mulsd   %xmm8, %xmm0
    movsd   %xmm0, -488(%rbp)
    /* C_B[4] = 0.5*rho_B*(u_B^2+v_B^2+w_B^2) + re_B */
    movsd   %xmm6, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm7, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm8, %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm5, %xmm0
    mulsd   .LC_05(%rip), %xmm0
    addsd   %xmm9, %xmm0
    movsd   %xmm0, -480(%rbp)

    /* Add nu*(C_A - C_B) to flux */
    mov     $0, %r11
.visc_add_loop:
    cmp     $5, %r11
    jge     .visc_next_face

    movsd   -560(%rbp, %r11, 8), %xmm0   /* C_A[i] */
    movsd   -512(%rbp, %r11, 8), %xmm1   /* C_B[i] */
    subsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0          /* nu*(C_A - C_B) */

    mov     %r10, %rax
    imul    $5, %rax
    add     %r11, %rax
    movsd   (%rbx, %rax, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbx, %rax, 8)

    inc     %r11
    jmp     .visc_add_loop

.visc_next_face:
    inc     %r10
    jmp     .visc_loop

.viscosity_skip:
    add     $1024, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.LC_abs_mask:    .quad   0x7fffffffffffffff
.LC_1e_99:       .double 1e-99
.LC_1e_36:       .double 1e-36
.LC_085:         .double 0.85
.LC_010:         .double 0.10
.LC_075:         .double 0.75
.LC_050:         .double 0.50
.LC_1:           .double 1.0
.LC_0:           .double 0.0
.LC_01:          .double 0.1
.LC_06:          .double 0.6
.LC_03:          .double 0.3
.LC_05:          .double 0.5
.LC_13_12:       .double 1.083333333333
.LC_025:         .double 0.25
.LC_5:           .double 5.0
.LC_6:           .double 6.0
.LC_7:           .double 7.0
.LC_11:          .double 11.0
