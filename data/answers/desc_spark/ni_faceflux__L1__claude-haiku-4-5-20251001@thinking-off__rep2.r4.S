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
    
    /* Allocate stack space: need space for:
       - flat array: (n+6)*8 bytes max
       - left/right states: (n+1)*7*8 bytes max
       - temp storage for computations
       Allocate generously - 16KB should be enough */
    sub     $16384, %rsp
    and     $-16, %rsp              /* Align to 16 bytes for SSE */
    
    /* Parameters (System V x86-64):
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
    
    mov     %rdi, %r12              /* r12 = n */
    mov     %rsi, %r13              /* r13 = q */
    mov     %rdx, %r14              /* r14 = shock */
    mov     %rcx, %r15              /* r15 = hybrid */
    mov     %r8, %rbx               /* rbx = flux */
    
    /* Save float parameters on stack */
    movsd   %xmm0, -8(%rbp)         /* tiny */
    movsd   %xmm1, -16(%rbp)        /* smalldens */
    movsd   %xmm2, -24(%rbp)        /* smallpres */
    movsd   %xmm3, -32(%rbp)        /* cvisc */
    
    /* Stack offsets from rsp:
       flat: 0 to (n+6)*8
       left: (n+7)*8 onwards
       right: left + (n+1)*7*8
    */
    
    lea     0(%rsp), %r10           /* flat base */
    lea     ((13)*8)(%rsp), %r8     /* states base (after flat for n=1 case) */
    
    /* Step 1: Compute flattening coefficients for c=-1..n */
    mov     $-1, %r9                /* c */
    
.flat_loop:
    cmp     %r12, %r9
    jg      .flat_done
    
    /* Get pressure values at c-2, c-1, c, c+1, c+2 */
    mov     %r9, %rax
    add     $1, %rax                /* c-2 cell index */
    call    .get_pressure           /* result in xmm0 */
    movsd   %xmm0, %xmm10
    
    mov     %r9, %rax
    add     $2, %rax                /* c-1 cell index */
    call    .get_pressure
    movsd   %xmm0, %xmm11
    
    mov     %r9, %rax
    add     $3, %rax                /* c cell index */
    call    .get_pressure
    movsd   %xmm0, %xmm12
    
    mov     %r9, %rax
    add     $4, %rax                /* c+1 cell index */
    call    .get_pressure
    movsd   %xmm0, %xmm13
    
    mov     %r9, %rax
    add     $5, %rax                /* c+2 cell index */
    call    .get_pressure
    movsd   %xmm0, %xmm14
    
    /* d1 = |p[c+1] - p[c-1]| */
    movsd   %xmm13, %xmm0
    subsd   %xmm11, %xmm0
    movsd   %xmm0, %xmm15
    andpd   .abs_mask(%rip), %xmm15
    
    /* d2 = |p[c+2] - p[c-2]| */
    movsd   %xmm14, %xmm0
    subsd   %xmm10, %xmm0
    andpd   .abs_mask(%rip), %xmm0
    maxsd   .tiny_1e99(%rip), %xmm0
    
    /* b = d1 / d2 */
    movsd   %xmm15, %xmm1
    divsd   %xmm0, %xmm1
    
    /* z = d1 / (gamma[c] * p[c]) */
    mov     %r9, %rax
    add     $3, %rax
    imul    $56, %rax
    movsd   40(%r13, %rax), %xmm2   /* gamma[c] */
    movsd   %xmm2, %xmm3
    mulsd   %xmm12, %xmm3
    movsd   %xmm15, %xmm4
    divsd   %xmm3, %xmm4
    
    /* a = max(0, min(1, (0.85-b)/0.10)) */
    movsd   .val_085(%rip), %xmm5
    subsd   %xmm1, %xmm5
    divsd   .val_010(%rip), %xmm5
    maxsd   .zero(%rip), %xmm5
    minsd   .one(%rip), %xmm5
    
    /* g = 1 */
    movsd   .one(%rip), %xmm6
    
    /* Check if u[c+1] < u[c] */
    mov     %r9, %rax
    add     $3, %rax
    imul    $56, %rax
    movsd   8(%r13, %rax), %xmm7    /* u[c] */
    
    mov     %r9, %rax
    add     $4, %rax
    imul    $56, %rax
    movsd   8(%r13, %rax), %xmm8    /* u[c+1] */
    
    ucomisd %xmm7, %xmm8
    jae     .no_adjust_g
    
    /* g = max(a, min(1, (0.75-z)/0.50)) */
    movsd   .val_075(%rip), %xmm9
    subsd   %xmm4, %xmm9
    divsd   .val_050(%rip), %xmm9
    minsd   .one(%rip), %xmm9
    maxsd   %xmm5, %xmm9
    movsd   %xmm9, %xmm6
    
.no_adjust_g:
    /* flat[c] = min(1, g) */
    minsd   .one(%rip), %xmm6
    
    /* Store in flat array at offset (c+3)*8 from rsp */
    mov     %r9, %rax
    add     $3, %rax
    movsd   %xmm6, (%r10, %rax, 8)
    
    inc     %r9
    jmp     .flat_loop
    
.flat_done:
    /* Step 2: Compute left and right states using WENO5 */
    mov     $0, %r9                 /* face f */
    lea     ((13)*8)(%rsp), %r10    /* states base */
    
.face_loop:
    cmp     %r12, %r9
    jge     .faces_done
    
    /* For each of 7 variables */
    mov     $0, %r11                /* variable k */
    
.var_loop:
    cmp     $7, %r11
    jge     .var_done
    
    /* Get s0..s4 from cells (f-2)..(f+2) with variable k */
    mov     %r9, %rax
    add     $1, %rax                /* cell f-2 */
    imul    $56, %rax
    add     %r11, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm4     /* s0 */
    
    mov     %r9, %rax
    add     $2, %rax
    imul    $56, %rax
    add     %r11, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm5     /* s1 */
    
    mov     %r9, %rax
    add     $3, %rax
    imul    $56, %rax
    add     %r11, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm6     /* s2 */
    
    mov     %r9, %rax
    add     $4, %rax
    imul    $56, %rax
    add     %r11, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm7     /* s3 */
    
    mov     %r9, %rax
    add     $5, %rax
    imul    $56, %rax
    add     %r11, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm8     /* s4 */
    
    /* Compute WENO smoothness indicators */
    /* b1 */
    movsd   %xmm4, %xmm9
    subsd   %xmm5, %xmm9
    subsd   %xmm5, %xmm9
    addsd   %xmm6, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .val_13_12(%rip), %xmm9
    
    movsd   %xmm4, %xmm0
    subsd   %xmm5, %xmm0
    subsd   %xmm5, %xmm0
    subsd   %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    addsd   %xmm6, %xmm0
    addsd   %xmm6, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .val_025(%rip), %xmm0
    addsd   %xmm0, %xmm9
    movsd   %xmm9, -256(%rbp)       /* b1 */
    
    /* b2 */
    movsd   %xmm5, %xmm9
    subsd   %xmm6, %xmm9
    subsd   %xmm6, %xmm9
    addsd   %xmm7, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .val_13_12(%rip), %xmm9
    
    movsd   %xmm5, %xmm0
    subsd   %xmm7, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .val_025(%rip), %xmm0
    addsd   %xmm0, %xmm9
    movsd   %xmm9, -264(%rbp)       /* b2 */
    
    /* b3 */
    movsd   %xmm6, %xmm9
    subsd   %xmm7, %xmm9
    subsd   %xmm7, %xmm9
    addsd   %xmm8, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .val_13_12(%rip), %xmm9
    
    movsd   %xmm6, %xmm0
    addsd   %xmm6, %xmm0
    addsd   %xmm6, %xmm0
    subsd   %xmm7, %xmm0
    subsd   %xmm7, %xmm0
    subsd   %xmm7, %xmm0
    subsd   %xmm7, %xmm0
    addsd   %xmm8, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .val_025(%rip), %xmm0
    addsd   %xmm0, %xmm9
    movsd   %xmm9, -272(%rbp)       /* b3 */
    
    /* Right stencil values */
    /* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   %xmm4, %xmm0
    addsd   %xmm4, %xmm0
    movsd   %xmm5, %xmm1
    mulsd   .val_7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm6, %xmm1
    mulsd   .val_11(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .val_6(%rip), %xmm0
    movsd   %xmm0, -280(%rbp)       /* R1 */
    
    /* R2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd   %xmm5, %xmm0
    xorpd   %xmm1, %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm6, %xmm0
    mulsd   .val_5(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm7, %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm1
    divsd   .val_6(%rip), %xmm1
    movsd   %xmm1, -288(%rbp)       /* R2 */
    
    /* R3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   %xmm6, %xmm0
    addsd   %xmm6, %xmm0
    movsd   %xmm7, %xmm1
    mulsd   .val_5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   %xmm8, %xmm0
    divsd   .val_6(%rip), %xmm0
    movsd   %xmm0, -296(%rbp)       /* R3 */
    
    /* Left stencil values */
    /* L1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd   %xmm4, %xmm0
    xorpd   %xmm1, %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm5, %xmm0
    mulsd   .val_5(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm1
    divsd   .val_6(%rip), %xmm1
    movsd   %xmm1, -304(%rbp)       /* L1 */
    
    /* L2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   %xmm5, %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm6, %xmm1
    mulsd   .val_5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   %xmm7, %xmm0
    divsd   .val_6(%rip), %xmm0
    movsd   %xmm0, -312(%rbp)       /* L2 */
    
    /* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   %xmm6, %xmm0
    mulsd   .val_11(%rip), %xmm0
    movsd   %xmm7, %xmm1
    mulsd   .val_7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .val_6(%rip), %xmm0
    movsd   %xmm0, -320(%rbp)       /* L3 */
    
    /* Compute weights */
    movsd   -256(%rbp), %xmm0       /* b1 */
    movsd   -264(%rbp), %xmm1       /* b2 */
    movsd   -272(%rbp), %xmm2       /* b3 */
    
    movsd   %xmm0, %xmm9
    subsd   %xmm2, %xmm9
    andpd   .abs_mask(%rip), %xmm9  /* tau */
    
    /* c1 = 1 + tau/(b1+1e-36) */
    movsd   %xmm0, %xmm3
    addsd   .tiny_1e36(%rip), %xmm3
    movsd   %xmm9, %xmm4
    divsd   %xmm3, %xmm4
    addsd   .one(%rip), %xmm4
    
    /* c2 = 1 + tau/(b2+1e-36) */
    movsd   %xmm1, %xmm3
    addsd   .tiny_1e36(%rip), %xmm3
    movsd   %xmm9, %xmm5
    divsd   %xmm3, %xmm5
    addsd   .one(%rip), %xmm5
    
    /* c3 = 1 + tau/(b3+1e-36) */
    movsd   %xmm2, %xmm3
    addsd   .tiny_1e36(%rip), %xmm3
    movsd   %xmm9, %xmm12
    divsd   %xmm3, %xmm12
    addsd   .one(%rip), %xmm12
    
    /* Right weights: 0.1*c1, 0.6*c2, 0.3*c3 */
    movsd   %xmm4, %xmm0
    mulsd   .val_01(%rip), %xmm0
    movsd   %xmm5, %xmm1
    mulsd   .val_06(%rip), %xmm1
    movsd   %xmm12, %xmm2
    mulsd   .val_03(%rip), %xmm2
    
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3            /* sum */
    
    movsd   -280(%rbp), %xmm7       /* R1 */
    movsd   -288(%rbp), %xmm8       /* R2 */
    movsd   -296(%rbp), %xmm9       /* R3 */
    
    movsd   %xmm0, %xmm10
    mulsd   %xmm7, %xmm10
    movsd   %xmm1, %xmm11
    mulsd   %xmm8, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm2, %xmm11
    mulsd   %xmm9, %xmm11
    addsd   %xmm11, %xmm10
    divsd   %xmm3, %xmm10           /* right value */
    
    /* Left weights: 0.3*c1, 0.6*c2, 0.1*c3 */
    movsd   %xmm4, %xmm0
    mulsd   .val_03(%rip), %xmm0
    movsd   %xmm5, %xmm1
    mulsd   .val_06(%rip), %xmm1
    movsd   %xmm12, %xmm2
    mulsd   .val_01(%rip), %xmm2
    
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3            /* sum */
    
    movsd   -304(%rbp), %xmm7       /* L1 */
    movsd   -312(%rbp), %xmm8       /* L2 */
    movsd   -320(%rbp), %xmm9       /* L3 */
    
    movsd   %xmm0, %xmm11
    mulsd   %xmm7, %xmm11
    movsd   %xmm1, %xmm13
    mulsd   %xmm8, %xmm13
    addsd   %xmm13, %xmm11
    movsd   %xmm2, %xmm13
    mulsd   %xmm9, %xmm13
    addsd   %xmm13, %xmm11
    divsd   %xmm3, %xmm11          /* left value */
    
    /* Apply flattening */
    mov     %r9, %rax
    add     $3, %rax
    movsd   (%r10, %rax, 8), %xmm0  /* flat[f] */
    
    movsd   %xmm10, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .one(%rip), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm6, %xmm2            /* s2 = middle value */
    addsd   %xmm2, %xmm1            /* flattened right */
    movsd   %xmm1, %xmm10
    
    movsd   %xmm11, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .one(%rip), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1            /* flattened left */
    movsd   %xmm1, %xmm11
    
    /* Check monotonicity: if (r-s2)*(s2-l) <= 0 then l=s2, r=s2 */
    movsd   %xmm10, %xmm0
    subsd   %xmm6, %xmm0            /* r - s2 */
    movsd   %xmm6, %xmm1
    subsd   %xmm11, %xmm1           /* s2 - l */
    mulsd   %xmm0, %xmm1
    ucomisd .zero(%rip), %xmm1
    ja      .mono_ok
    movsd   %xmm6, %xmm10
    movsd   %xmm6, %xmm11
    
.mono_ok:
    /* Apply minimum values */
    cmp     $0, %r11
    jne     .skip_left_rho_min
    movsd   -16(%rbp), %xmm0
    maxsd   %xmm0, %xmm11
.skip_left_rho_min:
    
    cmp     $4, %r11
    jne     .skip_left_p_min
    movsd   -24(%rbp), %xmm0
    maxsd   %xmm0, %xmm11
.skip_left_p_min:
    
    cmp     $0, %r11
    jne     .skip_right_rho_min
    movsd   -16(%rbp), %xmm0
    maxsd   %xmm0, %xmm10
.skip_right_rho_min:
    
    cmp     $4, %r11
    jne     .skip_right_p_min
    movsd   -24(%rbp), %xmm0
    maxsd   %xmm0, %xmm10
.skip_right_p_min:
    
    /* Store states */
    mov     %r9, %rax
    imul    $56, %rax               /* f*56 for 7 doubles */
    add     %r11, %rax
    imul    $8, %rax
    
    movsd   %xmm11, (%r10, %rax)    /* left[f*7+k] */
    movsd   %xmm10, (56*7)(%r10, %rax)  /* right[f*7+k] */
    
    inc     %r11
    jmp     .var_loop
    
.var_done:
    inc     %r9
    jmp     .face_loop
    
.faces_done:
    /* Step 3: Riemann solver */
    mov     $0, %r9                 /* face f */
    
.riemann_loop:
    cmp     %r12, %r9
    jge     .riemann_done
    
    /* Get left and right states */
    mov     %r9, %rax
    sub     $1, %rax
    imul    $56, %rax
    lea     (%r10, %rax), %r8       /* right[f-1] base */
    
    mov     %r9, %rax
    imul    $56, %rax
    lea     (56*7)(%r10, %rax), %rcx /* left[f] base */
    
    /* Load states */
    movsd   (%r8), %xmm4            /* rho_L */
    movsd   8(%r8), %xmm5           /* u_L */
    movsd   16(%r8), %xmm6          /* v_L */
    movsd   24(%r8), %xmm7          /* w_L */
    movsd   32(%r8), %xmm8          /* p_L */
    movsd   40(%r8), %xmm9          /* gamma_L */
    movsd   48(%r8), %xmm10         /* re_L */
    
    movsd   (%rcx), %xmm11          /* rho_R */
    movsd   8(%rcx), %xmm12         /* u_R */
    movsd   16(%rcx), %xmm13        /* v_R */
    movsd   24(%rcx), %xmm14        /* w_R */
    movsd   32(%rcx), %xmm15        /* p_R */
    
    /* Check tiny */
    movsd   -8(%rbp), %xmm0
    ucomisd %xmm0, %xmm4
    jb      .riemann_zero
    ucomisd %xmm0, %xmm11
    jb      .riemann_zero
    ucomisd %xmm0, %xmm8
    jb      .riemann_zero
    ucomisd %xmm0, %xmm15
    jb      .riemann_zero
    
    /* Compute wave speeds */
    movsd   %xmm9, %xmm0
    mulsd   %xmm8, %xmm0
    divsd   %xmm4, %xmm0
    sqrtsd  %xmm0, %xmm0            /* c_L */
    
    movsd   40(%rcx), %xmm1         /* gamma_R */
    movsd   %xmm1, %xmm2
    mulsd   %xmm15, %xmm2
    divsd   %xmm11, %xmm2
    sqrtsd  %xmm2, %xmm2            /* c_R */
    
    /* SL = min(u_L - c_L, u_R - c_R) */
    movsd   %xmm5, %xmm3
    subsd   %xmm0, %xmm3
    movsd   %xmm12, %xmm1
    subsd   %xmm2, %xmm1
    minsd   %xmm1, %xmm3            /* SL */
    
    /* SR = max(u_L + c_L, u_R + c_R) */
    movsd   %xmm5, %xmm13
    addsd   %xmm0, %xmm13
    movsd   %xmm12, %xmm1
    addsd   %xmm2, %xmm1
    maxsd   %xmm1, %xmm13           /* SR */
    
    /* Build U and F */
    /* U_L */
    movsd   %xmm4, -328(%rbp)       /* rho */
    movsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, -320(%rbp)       /* rho*u */
    movsd   %xmm4, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, -312(%rbp)       /* rho*v */
    movsd   %xmm4, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, -304(%rbp)       /* rho*w */
    
    movsd   %xmm5, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm6, %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm7, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0
    mulsd   .val_05(%rip), %xmm0
    addsd   %xmm10, %xmm0
    movsd   %xmm0, -296(%rbp)       /* e */
    
    /* U_R */
    movsd   %xmm11, -280(%rbp)      /* rho */
    movsd   %xmm11, %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, -272(%rbp)       /* rho*u */
    movsd   %xmm11, %xmm0
    movsd   16(%rcx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -264(%rbp)       /* rho*v */
    movsd   %xmm11, %xmm0
    movsd   24(%rcx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -256(%rbp)       /* rho*w */
    
    movsd   %xmm12, %xmm0
    mulsd   %xmm12, %xmm0
    movsd   16(%rcx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rcx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm11, %xmm0
    mulsd   .val_05(%rip), %xmm0
    movsd   48(%rcx), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -248(%rbp)       /* e */
    
    /* Compute F_L = U_L * u_L with pressure term */
    movsd   -328(%rbp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, -232(%rbp)       /* F_L[0] */
    
    movsd   -320(%rbp), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   %xmm8, %xmm0
    movsd   %xmm0, -224(%rbp)       /* F_L[1] */
    
    movsd   -312(%rbp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, -216(%rbp)       /* F_L[2] */
    
    movsd   -304(%rbp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, -208(%rbp)       /* F_L[3] */
    
    movsd   -296(%rbp), %xmm0
    addsd   %xmm8, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, -200(%rbp)       /* F_L[4] */
    
    /* Compute F_R = U_R * u_R with pressure term */
    movsd   -280(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, -184(%rbp)       /* F_R[0] */
    
    movsd   -272(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm0, -176(%rbp)       /* F_R[1] */
    
    movsd   -264(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, -168(%rbp)       /* F_R[2] */
    
    movsd   -256(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, -160(%rbp)       /* F_R[3] */
    
    movsd   -248(%rbp), %xmm0
    addsd   %xmm15, %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, -152(%rbp)       /* F_R[4] */
    
    /* Choose flux */
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    ja      .use_fl_riemann
    
    ucomisd %xmm0, %xmm13
    jb      .use_fr_riemann
    
    /* Use HLL solver */
    movsd   %xmm13, %xmm0
    subsd   %xmm3, %xmm0            /* SR - SL */
    
    mov     $0, %r11
.hll_loop:
    cmp     $5, %r11
    jge     .riemann_flux_done
    
    movsd   -232(%rbp, %r11, 8), %xmm1  /* F_L[i] */
    movsd   %xmm13, %xmm2
    mulsd   %xmm1, %xmm2
    
    movsd   -184(%rbp, %r11, 8), %xmm1  /* F_R[i] */
    movsd   %xmm3, %xmm4
    mulsd   %xmm1, %xmm4
    subsd   %xmm4, %xmm2
    
    movsd   -280(%rbp, %r11, 8), %xmm1  /* U_R[i] */
    movsd   -328(%rbp, %r11, 8), %xmm4  /* U_L[i] */
    subsd   %xmm4, %xmm1
    movsd   %xmm13, %xmm4
    mulsd   %xmm3, %xmm4
    mulsd   %xmm1, %xmm4
    addsd   %xmm4, %xmm2
    
    divsd   %xmm0, %xmm2
    
    mov     %r9, %rax
    imul    $5, %rax
    add     %r11, %rax
    movsd   %xmm2, (%rbx, %rax, 8)
    
    inc     %r11
    jmp     .hll_loop
    
.use_fl_riemann:
    mov     $0, %r11
.fl_loop_riemann:
    cmp     $5, %r11
    jge     .riemann_flux_done
    
    movsd   -232(%rbp, %r11, 8), %xmm0
    mov     %r9, %rax
    imul    $5, %rax
    add     %r11, %rax
    movsd   %xmm0, (%rbx, %rax, 8)
    
    inc     %r11
    jmp     .fl_loop_riemann
    
.use_fr_riemann:
    mov     $0, %r11
.fr_loop_riemann:
    cmp     $5, %r11
    jge     .riemann_flux_done
    
    movsd   -184(%rbp, %r11, 8), %xmm0
    mov     %r9, %rax
    imul    $5, %rax
    add     %r11, %rax
    movsd   %xmm0, (%rbx, %rax, 8)
    
    inc     %r11
    jmp     .fr_loop_riemann
    
.riemann_zero:
    mov     %r9, %rax
    imul    $5, %rax
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbx, %rax, 8)
    movsd   %xmm0, 8(%rbx, %rax, 8)
    movsd   %xmm0, 16(%rbx, %rax, 8)
    movsd   %xmm0, 24(%rbx, %rax, 8)
    movsd   %xmm0, 32(%rbx, %rax, 8)
    
.riemann_flux_done:
    inc     %r9
    jmp     .riemann_loop
    
.riemann_done:
    /* Step 4: Artificial viscosity */
    cmp     $0, %r15d
    je      .cleanup
    
    movsd   -32(%rbp), %xmm0
    ucomisd .zero(%rip), %xmm0
    je      .cleanup
    
    mov     $0, %r9
.visc_loop:
    cmp     %r12, %r9
    jge     .cleanup
    
    /* Get cells f-1 and f */
    mov     %r9, %rax
    sub     $1, %rax
    add     $3, %rax
    imul    $56, %rax
    mov     %rax, %r8               /* cell A */
    
    mov     %r9, %rax
    add     $3, %rax
    imul    $56, %rax
    mov     %rax, %rcx              /* cell B */
    
    movsd   8(%r13, %r8), %xmm1     /* u_A */
    movsd   8(%r13, %rcx), %xmm2    /* u_B */
    
    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3
    maxsd   .zero(%rip), %xmm3
    movsd   -32(%rbp), %xmm4
    mulsd   %xmm3, %xmm4            /* nu */
    
    /* Build conservative vars */
    movsd   (%r13, %r8), %xmm5      /* rho_A */
    movsd   8(%r13, %r8), %xmm6     /* u_A */
    movsd   16(%r13, %r8), %xmm7    /* v_A */
    movsd   24(%r13, %r8), %xmm8    /* w_A */
    movsd   48(%r13, %r8), %xmm10   /* re_A */
    
    /* C_A[0] = rho_A */
    movsd   %xmm5, -400(%rbp)
    /* C_A[1] = rho_A*u_A */
    movsd   %xmm5, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, -392(%rbp)
    /* C_A[2] = rho_A*v_A */
    movsd   %xmm5, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, -384(%rbp)
    /* C_A[3] = rho_A*w_A */
    movsd   %xmm5, %xmm0
    mulsd   %xmm8, %xmm0
    movsd   %xmm0, -376(%rbp)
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
    mulsd   .val_05(%rip), %xmm0
    addsd   %xmm10, %xmm0
    movsd   %xmm0, -368(%rbp)
    
    movsd   (%r13, %rcx), %xmm5     /* rho_B */
    movsd   8(%r13, %rcx), %xmm6    /* u_B */
    movsd   16(%r13, %rcx), %xmm7   /* v_B */
    movsd   24(%r13, %rcx), %xmm8   /* w_B */
    movsd   48(%r13, %rcx), %xmm10  /* re_B */
    
    /* C_B[0] = rho_B */
    movsd   %xmm5, -352(%rbp)
    /* C_B[1] = rho_B*u_B */
    movsd   %xmm5, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, -344(%rbp)
    /* C_B[2] = rho_B*v_B */
    movsd   %xmm5, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, -336(%rbp)
    /* C_B[3] = rho_B*w_B */
    movsd   %xmm5, %xmm0
    mulsd   %xmm8, %xmm0
    movsd   %xmm0, -328(%rbp)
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
    mulsd   .val_05(%rip), %xmm0
    addsd   %xmm10, %xmm0
    movsd   %xmm0, -320(%rbp)
    
    /* Add nu*(C_A - C_B) to flux */
    mov     $0, %r11
.visc_add_loop:
    cmp     $5, %r11
    jge     .visc_next
    
    movsd   -400(%rbp, %r11, 8), %xmm0   /* C_A[i] */
    movsd   -352(%rbp, %r11, 8), %xmm1   /* C_B[i] */
    subsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0
    
    mov     %r9, %rax
    imul    $5, %rax
    add     %r11, %rax
    movsd   (%rbx, %rax, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbx, %rax, 8)
    
    inc     %r11
    jmp     .visc_add_loop
    
.visc_next:
    inc     %r9
    jmp     .visc_loop
    
.cleanup:
    add     $16384, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

/* Helper: get pressure of cell at index eax (accounting for q offset)
   Result in xmm0 */
.get_pressure:
    imul    $56, %rax
    movsd   32(%r13, %rax), %xmm0
    ret

.section .rodata
.align 8
.abs_mask:       .quad 0x7fffffffffffffff
.zero:           .double 0.0
.one:            .double 1.0
.val_01:         .double 0.1
.val_03:         .double 0.3
.val_05:         .double 0.5
.val_06:         .double 0.6
.tiny_1e36:      .double 1e-36
.tiny_1e99:      .double 1e-99
.val_010:        .double 0.10
.val_025:        .double 0.25
.val_050:        .double 0.50
.val_075:        .double 0.75
.val_085:        .double 0.85
.val_5:          .double 5.0
.val_6:          .double 6.0
.val_7:          .double 7.0
.val_11:         .double 11.0
.val_13_12:      .double 1.083333333333
