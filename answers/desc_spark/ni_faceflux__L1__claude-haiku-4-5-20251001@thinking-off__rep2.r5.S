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
    
    /* Parameters:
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
    
    /* Save float parameters */
    movsd   %xmm0, -8(%rbp)         /* tiny */
    movsd   %xmm1, -16(%rbp)        /* smalldens */
    movsd   %xmm2, -24(%rbp)        /* smallpres */
    movsd   %xmm3, -32(%rbp)        /* cvisc */
    
    /* Allocate stack: flat(n+6)*8 + left*(n+1)*56 + right*(n+1)*56 + workspace */
    mov     %r12, %rax
    add     $6, %rax
    imul    $8, %rax                /* flat size */
    mov     %rax, %r11              /* flat_size */
    
    mov     %r12, %rax
    add     $1, %rax
    imul    $56, %rax               /* left/right size each */
    mov     %rax, %r10              /* state_size */
    
    /* Total: flat + left + right + workspace */
    mov     %r11, %rax
    add     %r10, %rax
    add     %r10, %rax
    add     $2048, %rax             /* workspace */
    
    sub     %rax, %rsp
    and     $-16, %rsp
    
    mov     %rsp, %r8               /* r8 = flat base */
    lea     (%r8, %r11), %r9        /* r9 = left base */
    lea     (%r9, %r10), %rcx       /* rcx = right base */
    
    /* Step 1: Compute flattening coefficients for c=-1..n */
    mov     $-1, %r11
.flat_loop:
    cmp     %r12, %r11
    jg      .flat_done
    
    /* Get pressures */
    mov     %r11, %rax
    add     $1, %rax                /* c-2 */
    add     $3, %rax
    imul    $56, %rax
    movsd   32(%r13, %rax), %xmm4   /* p[c-2] */
    
    mov     %r11, %rax
    add     $2, %rax                /* c-1 */
    add     $3, %rax
    imul    $56, %rax
    movsd   32(%r13, %rax), %xmm5   /* p[c-1] */
    
    mov     %r11, %rax
    add     $3, %rax                /* c */
    add     $3, %rax
    imul    $56, %rax
    movsd   32(%r13, %rax), %xmm6   /* p[c] */
    movsd   40(%r13, %rax), %xmm10  /* gamma[c] */
    
    mov     %r11, %rax
    add     $4, %rax                /* c+1 */
    add     $3, %rax
    imul    $56, %rax
    movsd   32(%r13, %rax), %xmm7   /* p[c+1] */
    movsd   8(%r13, %rax), %xmm11   /* u[c+1] */
    
    mov     %r11, %rax
    add     $5, %rax                /* c+2 */
    add     $3, %rax
    imul    $56, %rax
    movsd   32(%r13, %rax), %xmm8   /* p[c+2] */
    
    mov     %r11, %rax
    add     $3, %rax
    imul    $56, %rax
    movsd   8(%r13, %rax), %xmm12   /* u[c] */
    
    /* d1 = |p[c+1] - p[c-1]| */
    movsd   %xmm7, %xmm0
    subsd   %xmm5, %xmm0
    andpd   .abs_mask(%rip), %xmm0  /* d1 */
    
    /* d2 = |p[c+2] - p[c-2]| */
    movsd   %xmm8, %xmm1
    subsd   %xmm4, %xmm1
    andpd   .abs_mask(%rip), %xmm1
    maxsd   .tiny_1e99(%rip), %xmm1 /* d2 */
    
    /* b = d1 / d2 */
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2            /* b */
    
    /* z = d1 / (gamma[c] * p[c]) */
    movsd   %xmm10, %xmm3
    mulsd   %xmm6, %xmm3
    movsd   %xmm0, %xmm4
    divsd   %xmm3, %xmm4            /* z */
    
    /* a = max(0, min(1, (0.85-b)/0.10)) */
    movsd   .val_085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .val_010(%rip), %xmm3
    maxsd   .zero(%rip), %xmm3
    minsd   .one(%rip), %xmm3       /* a */
    
    /* g = 1 */
    movsd   .one(%rip), %xmm5
    
    /* if u[c+1] < u[c]: g = max(a, min(1, (0.75-z)/0.50)) */
    ucomisd %xmm12, %xmm11
    jae     .no_adjust_g
    
    movsd   .val_075(%rip), %xmm9
    subsd   %xmm4, %xmm9
    divsd   .val_050(%rip), %xmm9
    minsd   .one(%rip), %xmm9
    maxsd   %xmm3, %xmm9
    movsd   %xmm9, %xmm5
    
.no_adjust_g:
    /* flat[c] = min(1, g) */
    minsd   .one(%rip), %xmm5
    
    /* Store in flat array */
    mov     %r11, %rax
    add     $3, %rax
    movsd   %xmm5, (%r8, %rax, 8)
    
    inc     %r11
    jmp     .flat_loop
    
.flat_done:
    /* Step 2: Compute face states using WENO5 */
    mov     $0, %r11                /* f */
    
.face_loop:
    cmp     %r12, %r11
    jge     .faces_done
    
    /* For each of 7 variables */
    mov     $0, %r13d               /* k */
    
.var_loop:
    cmp     $7, %r13d
    jge     .var_done
    
    /* Get s0..s4 */
    mov     %r11, %rax
    add     $1, %rax
    add     $3, %rax
    imul    $56, %rax
    add     %r13, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm4     /* s0 */
    
    mov     %r11, %rax
    add     $2, %rax
    add     $3, %rax
    imul    $56, %rax
    add     %r13, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm5     /* s1 */
    
    mov     %r11, %rax
    add     $3, %rax
    add     $3, %rax
    imul    $56, %rax
    add     %r13, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm6     /* s2 */
    
    mov     %r11, %rax
    add     $4, %rax
    add     $3, %rax
    imul    $56, %rax
    add     %r13, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm7     /* s3 */
    
    mov     %r11, %rax
    add     $5, %rax
    add     $3, %rax
    imul    $56, %rax
    add     %r13, %rax
    imul    $8, %rax
    movsd   (%r13, %rax), %xmm8     /* s4 */
    
    /* Compute smoothness indicators */
    /* b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2 */
    movsd   %xmm4, %xmm0
    subsd   %xmm5, %xmm0
    subsd   %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .val_13_12(%rip), %xmm0
    
    movsd   %xmm4, %xmm1
    movsd   %xmm5, %xmm2
    mulsd   .val_4(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm6, %xmm2
    mulsd   .val_3(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .val_025(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -2048(%rsp)      /* b1 */
    
    /* b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2 */
    movsd   %xmm5, %xmm0
    subsd   %xmm6, %xmm0
    subsd   %xmm6, %xmm0
    addsd   %xmm7, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .val_13_12(%rip), %xmm0
    
    movsd   %xmm5, %xmm1
    subsd   %xmm7, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .val_025(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -2040(%rsp)      /* b2 */
    
    /* b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2 */
    movsd   %xmm6, %xmm0
    subsd   %xmm7, %xmm0
    subsd   %xmm7, %xmm0
    addsd   %xmm8, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .val_13_12(%rip), %xmm0
    
    movsd   %xmm6, %xmm1
    mulsd   .val_3(%rip), %xmm1
    movsd   %xmm7, %xmm2
    mulsd   .val_4(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   %xmm8, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .val_025(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -2032(%rsp)      /* b3 */
    
    /* Compute R stencils */
    /* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   %xmm4, %xmm0
    addsd   %xmm0, %xmm0
    movsd   %xmm5, %xmm1
    mulsd   .val_7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm6, %xmm1
    mulsd   .val_11(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .val_6(%rip), %xmm0
    movsd   %xmm0, -2024(%rsp)      /* R1 */
    
    /* R2 = (-s1 + 5*s2 + 2*s3)/6 */
    xorpd   %xmm0, %xmm0
    subsd   %xmm5, %xmm0
    movsd   %xmm6, %xmm1
    mulsd   .val_5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .val_6(%rip), %xmm0
    movsd   %xmm0, -2016(%rsp)      /* R2 */
    
    /* R3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm0
    movsd   %xmm7, %xmm1
    mulsd   .val_5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   %xmm8, %xmm0
    divsd   .val_6(%rip), %xmm0
    movsd   %xmm0, -2008(%rsp)      /* R3 */
    
    /* Compute L stencils */
    /* L1 = (-s0 + 5*s1 + 2*s2)/6 */
    xorpd   %xmm0, %xmm0
    subsd   %xmm4, %xmm0
    movsd   %xmm5, %xmm1
    mulsd   .val_5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .val_6(%rip), %xmm0
    movsd   %xmm0, -2000(%rsp)      /* L1 */
    
    /* L2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   %xmm5, %xmm0
    addsd   %xmm0, %xmm0
    movsd   %xmm6, %xmm1
    mulsd   .val_5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   %xmm7, %xmm0
    divsd   .val_6(%rip), %xmm0
    movsd   %xmm0, -1992(%rsp)      /* L2 */
    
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
    movsd   %xmm0, -1984(%rsp)      /* L3 */
    
    /* Compute weights */
    movsd   -2048(%rsp), %xmm0      /* b1 */
    movsd   -2040(%rsp), %xmm1      /* b2 */
    movsd   -2032(%rsp), %xmm2      /* b3 */
    
    movsd   %xmm0, %xmm9
    subsd   %xmm2, %xmm9
    andpd   .abs_mask(%rip), %xmm9  /* tau */
    
    /* c1, c2, c3 */
    movsd   %xmm0, %xmm3
    addsd   .tiny_1e36(%rip), %xmm3
    movsd   %xmm9, %xmm10
    divsd   %xmm3, %xmm10
    addsd   .one(%rip), %xmm10      /* c1 */
    
    movsd   %xmm1, %xmm3
    addsd   .tiny_1e36(%rip), %xmm3
    movsd   %xmm9, %xmm11
    divsd   %xmm3, %xmm11
    addsd   .one(%rip), %xmm11      /* c2 */
    
    movsd   %xmm2, %xmm3
    addsd   .tiny_1e36(%rip), %xmm3
    movsd   %xmm9, %xmm12
    divsd   %xmm3, %xmm12
    addsd   .one(%rip), %xmm12      /* c3 */
    
    /* Right weights: 0.1*c1, 0.6*c2, 0.3*c3 */
    movsd   %xmm10, %xmm0
    mulsd   .val_01(%rip), %xmm0
    movsd   %xmm11, %xmm1
    mulsd   .val_06(%rip), %xmm1
    movsd   %xmm12, %xmm2
    mulsd   .val_03(%rip), %xmm2
    
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3            /* sum */
    
    movsd   -2024(%rsp), %xmm7      /* R1 */
    movsd   -2016(%rsp), %xmm8      /* R2 */
    movsd   -2008(%rsp), %xmm9      /* R3 */
    
    movsd   %xmm0, %xmm13
    mulsd   %xmm7, %xmm13
    movsd   %xmm1, %xmm14
    mulsd   %xmm8, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   %xmm9, %xmm14
    addsd   %xmm14, %xmm13
    divsd   %xmm3, %xmm13           /* r */
    
    /* Left weights: 0.3*c1, 0.6*c2, 0.1*c3 */
    movsd   %xmm10, %xmm0
    mulsd   .val_03(%rip), %xmm0
    movsd   %xmm11, %xmm1
    mulsd   .val_06(%rip), %xmm1
    movsd   %xmm12, %xmm2
    mulsd   .val_01(%rip), %xmm2
    
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3            /* sum */
    
    movsd   -2000(%rsp), %xmm7      /* L1 */
    movsd   -1992(%rsp), %xmm8      /* L2 */
    movsd   -1984(%rsp), %xmm9      /* L3 */
    
    movsd   %xmm0, %xmm14
    mulsd   %xmm7, %xmm14
    movsd   %xmm1, %xmm15
    mulsd   %xmm8, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm2, %xmm15
    mulsd   %xmm9, %xmm15
    addsd   %xmm15, %xmm14
    divsd   %xmm3, %xmm14           /* l */
    
    /* Apply flattening */
    mov     %r11, %rax
    add     $3, %rax
    movsd   (%r8, %rax, 8), %xmm0   /* flat[f] */
    
    movsd   %xmm13, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .one(%rip), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm6, %xmm2            /* s2 */
    addsd   %xmm2, %xmm1
    movsd   %xmm1, %xmm13
    
    movsd   %xmm14, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .one(%rip), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, %xmm14
    
    /* Check monotonicity */
    movsd   %xmm13, %xmm0
    subsd   %xmm6, %xmm0            /* r - s2 */
    movsd   %xmm6, %xmm1
    subsd   %xmm14, %xmm1           /* s2 - l */
    mulsd   %xmm0, %xmm1
    ucomisd .zero(%rip), %xmm1
    ja      .mono_ok
    movsd   %xmm6, %xmm13
    movsd   %xmm6, %xmm14
    
.mono_ok:
    /* Apply mins */
    cmp     $0, %r13d
    jne     .skip_left_rho_min
    movsd   -16(%rbp), %xmm0
    maxsd   %xmm0, %xmm14
.skip_left_rho_min:
    
    cmp     $4, %r13d
    jne     .skip_left_p_min
    movsd   -24(%rbp), %xmm0
    maxsd   %xmm0, %xmm14
.skip_left_p_min:
    
    cmp     $0, %r13d
    jne     .skip_right_rho_min
    movsd   -16(%rbp), %xmm0
    maxsd   %xmm0, %xmm13
.skip_right_rho_min:
    
    cmp     $4, %r13d
    jne     .skip_right_p_min
    movsd   -24(%rbp), %xmm0
    maxsd   %xmm0, %xmm13
.skip_right_p_min:
    
    /* Store states */
    mov     %r11, %rax
    imul    $56, %rax
    add     %r13, %rax
    imul    $8, %rax
    movsd   %xmm14, (%r9, %rax)     /* left[f*7+k] */
    movsd   %xmm13, (%rcx, %rax)    /* right[f*7+k] */
    
    inc     %r13d
    jmp     .var_loop
    
.var_done:
    inc     %r11
    jmp     .face_loop
    
.faces_done:
    /* Step 3: Riemann solver */
    mov     $0, %r11                /* f */
    
.riemann_loop:
    cmp     %r12, %r11
    jge     .riemann_done
    
    /* Get left and right state pointers */
    mov     %r11, %rax
    sub     $1, %rax
    imul    $56, %rax
    lea     (%rcx, %rax), %r8       /* right[f-1] */
    
    mov     %r11, %rax
    imul    $56, %rax
    lea     (%r9, %rax), %r13       /* left[f] */
    
    /* Load states */
    movsd   (%r8), %xmm4            /* rho_L */
    movsd   8(%r8), %xmm5           /* u_L */
    movsd   16(%r8), %xmm6          /* v_L */
    movsd   24(%r8), %xmm7          /* w_L */
    movsd   32(%r8), %xmm8          /* p_L */
    movsd   40(%r8), %xmm9          /* gamma_L */
    movsd   48(%r8), %xmm10         /* re_L */
    
    movsd   (%r13), %xmm11          /* rho_R */
    movsd   8(%r13), %xmm12         /* u_R */
    movsd   16(%r13), %xmm14        /* v_R */
    movsd   24(%r13), %xmm15        /* w_R */
    movsd   32(%r13), %xmm0         /* p_R */
    movsd   40(%r13), %xmm1         /* gamma_R */
    movsd   48(%r13), %xmm2         /* re_R */
    
    /* Store for later */
    movsd   %xmm0, -2048(%rsp)      /* p_R */
    movsd   %xmm1, -2040(%rsp)      /* gamma_R */
    movsd   %xmm2, -2032(%rsp)      /* re_R */
    
    /* Check tiny */
    movsd   -8(%rbp), %xmm0
    ucomisd %xmm0, %xmm4
    jb      .riemann_zero
    ucomisd %xmm0, %xmm11
    jb      .riemann_zero
    ucomisd %xmm0, %xmm8
    jb      .riemann_zero
    movsd   -2048(%rsp), %xmm3
    ucomisd %xmm0, %xmm3
    jb      .riemann_zero
    
    /* Compute wave speeds */
    movsd   %xmm9, %xmm0
    mulsd   %xmm8, %xmm0
    divsd   %xmm4, %xmm0
    sqrtsd  %xmm0, %xmm0            /* c_L */
    
    movsd   -2040(%rsp), %xmm1
    movsd   -2048(%rsp), %xmm2
    movsd   %xmm1, %xmm3
    mulsd   %xmm2, %xmm3
    divsd   %xmm11, %xmm3
    sqrtsd  %xmm3, %xmm3            /* c_R */
    
    /* SL */
    movsd   %xmm5, %xmm13
    subsd   %xmm0, %xmm13
    movsd   %xmm12, %xmm14
    subsd   %xmm3, %xmm14
    minsd   %xmm14, %xmm13
    
    /* SR */
    movsd   %xmm5, %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm12, %xmm3
    addsd   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   %xmm2, -2024(%rsp)      /* SR */
    
    /* Build U_L and U_R */
    movsd   %xmm4, -1976(%rsp)      /* U_L[0] */
    movsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, -1968(%rsp)      /* U_L[1] */
    movsd   %xmm4, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, -1960(%rsp)      /* U_L[2] */
    movsd   %xmm4, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, -1952(%rsp)      /* U_L[3] */
    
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
    movsd   %xmm0, -1944(%rsp)      /* U_L[4] */
    
    movsd   %xmm11, -1928(%rsp)     /* U_R[0] */
    movsd   %xmm11, %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, -1920(%rsp)      /* U_R[1] */
    movsd   %xmm11, %xmm0
    mulsd   %xmm14, %xmm0
    movsd   %xmm0, -1912(%rsp)      /* U_R[2] */
    movsd   %xmm11, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, -1904(%rsp)      /* U_R[3] */
    
    movsd   %xmm12, %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm14, %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm15, %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm11, %xmm0
    mulsd   .val_05(%rip), %xmm0
    movsd   -2032(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1896(%rsp)      /* U_R[4] */
    
    /* Compute F_L */
    movsd   -1976(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, -1880(%rsp)      /* F_L[0] */
    
    movsd   -1968(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   %xmm8, %xmm0
    movsd   %xmm0, -1872(%rsp)      /* F_L[1] */
    
    movsd   -1960(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, -1864(%rsp)      /* F_L[2] */
    
    movsd   -1952(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, -1856(%rsp)      /* F_L[3] */
    
    movsd   -1944(%rsp), %xmm0
    addsd   %xmm8, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, -1848(%rsp)      /* F_L[4] */
    
    /* Compute F_R */
    movsd   -1928(%rsp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, -1832(%rsp)      /* F_R[0] */
    
    movsd   -1920(%rsp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   -2048(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1824(%rsp)      /* F_R[1] */
    
    movsd   -1912(%rsp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, -1816(%rsp)      /* F_R[2] */
    
    movsd   -1904(%rsp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, -1808(%rsp)      /* F_R[3] */
    
    movsd   -1896(%rsp), %xmm0
    movsd   -2048(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, -1800(%rsp)      /* F_R[4] */
    
    /* Choose flux based on wave speeds */
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm13
    ja      .use_fl
    
    movsd   -2024(%rsp), %xmm2
    ucomisd %xmm0, %xmm2
    jb      .use_fr
    
    /* HLL case */
    movsd   -2024(%rsp), %xmm0
    subsd   %xmm13, %xmm0           /* SR - SL */
    
    mov     $0, %r10
.hll_apply:
    cmp     $5, %r10
    jge     .riemann_next
    
    movsd   -1880(%rsp, %r10, 8), %xmm1  /* F_L[i] */
    movsd   -2024(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    
    movsd   -1832(%rsp, %r10, 8), %xmm1  /* F_R[i] */
    mulsd   %xmm13, %xmm1
    subsd   %xmm1, %xmm2
    
    movsd   -1928(%rsp, %r10, 8), %xmm1  /* U_R[i] */
    movsd   -1976(%rsp, %r10, 8), %xmm4  /* U_L[i] */
    subsd   %xmm4, %xmm1
    movsd   -2024(%rsp), %xmm4
    mulsd   %xmm13, %xmm4
    mulsd   %xmm1, %xmm4
    addsd   %xmm4, %xmm2
    
    divsd   %xmm0, %xmm2
    
    mov     %r11, %rax
    imul    $5, %rax
    add     %r10, %rax
    movsd   %xmm2, (%rbx, %rax, 8)
    
    inc     %r10
    jmp     .hll_apply
    
.use_fl:
    mov     $0, %r10
.fl_apply:
    cmp     $5, %r10
    jge     .riemann_next
    
    movsd   -1880(%rsp, %r10, 8), %xmm0
    mov     %r11, %rax
    imul    $5, %rax
    add     %r10, %rax
    movsd   %xmm0, (%rbx, %rax, 8)
    
    inc     %r10
    jmp     .fl_apply
    
.use_fr:
    mov     $0, %r10
.fr_apply:
    cmp     $5, %r10
    jge     .riemann_next
    
    movsd   -1832(%rsp, %r10, 8), %xmm0
    mov     %r11, %rax
    imul    $5, %rax
    add     %r10, %rax
    movsd   %xmm0, (%rbx, %rax, 8)
    
    inc     %r10
    jmp     .fr_apply
    
.riemann_zero:
    mov     %r11, %rax
    imul    $5, %rax
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbx, %rax, 8)
    movsd   %xmm0, 8(%rbx, %rax, 8)
    movsd   %xmm0, 16(%rbx, %rax, 8)
    movsd   %xmm0, 24(%rbx, %rax, 8)
    movsd   %xmm0, 32(%rbx, %rax, 8)
    
.riemann_next:
    inc     %r11
    jmp     .riemann_loop
    
.riemann_done:
    /* Step 4: Artificial viscosity */
    movsd   -32(%rbp), %xmm0
    ucomisd .zero(%rip), %xmm0
    je      .cleanup
    
    mov     $0, %r11
.visc_loop:
    cmp     %r12, %r11
    jge     .cleanup
    
    /* Get cells f-1 and f with proper indexing */
    mov     %r11, %rax
    sub     $1, %rax
    add     $3, %rax
    imul    $56, %rax
    
    mov     %r11, %r10
    add     $3, %r10
    imul    $56, %r10
    
    /* Use original q pointer for computing nu */
    mov     %rax, %r8
    mov     %r10, %rcx
    
    movsd   8(%rdi, %r8), %xmm1     /* u_A */
    movsd   8(%rdi, %rcx), %xmm2    /* u_B */
    
    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3
    maxsd   .zero(%rip), %xmm3
    movsd   -32(%rbp), %xmm4
    mulsd   %xmm3, %xmm4            /* nu */
    
    /* Build conservative vars - use q instead of r13 */
    movsd   (%rdi, %r8), %xmm5      /* rho_A */
    movsd   8(%rdi, %r8), %xmm6     /* u_A */
    movsd   16(%rdi, %r8), %xmm7    /* v_A */
    movsd   24(%rdi, %r8), %xmm9    /* w_A */
    movsd   48(%rdi, %r8), %xmm10   /* re_A */
    
    movsd   %xmm5, -1784(%rsp)      /* C_A[0] */
    movsd   %xmm5, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, -1776(%rsp)      /* C_A[1] */
    movsd   %xmm5, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, -1768(%rsp)      /* C_A[2] */
    movsd   %xmm5, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   %xmm0, -1760(%rsp)      /* C_A[3] */
    
    movsd   %xmm6, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm7, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm9, %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm5, %xmm0
    mulsd   .val_05(%rip), %xmm0
    addsd   %xmm10, %xmm0
    movsd   %xmm0, -1752(%rsp)      /* C_A[4] */
    
    movsd   (%rdi, %rcx), %xmm5     /* rho_B */
    movsd   8(%rdi, %rcx), %xmm6    /* u_B */
    movsd   16(%rdi, %rcx), %xmm7   /* v_B */
    movsd   24(%rdi, %rcx), %xmm9   /* w_B */
    movsd   48(%rdi, %rcx), %xmm10  /* re_B */
    
    movsd   %xmm5, -1736(%rsp)      /* C_B[0] */
    movsd   %xmm5, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, -1728(%rsp)      /* C_B[1] */
    movsd   %xmm5, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, -1720(%rsp)      /* C_B[2] */
    movsd   %xmm5, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   %xmm0, -1712(%rsp)      /* C_B[3] */
    
    movsd   %xmm6, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm7, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm9, %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm5, %xmm0
    mulsd   .val_05(%rip), %xmm0
    addsd   %xmm10, %xmm0
    movsd   %xmm0, -1704(%rsp)      /* C_B[4] */
    
    /* Add nu*(C_A - C_B) to flux */
    mov     $0, %r10
.visc_add:
    cmp     $5, %r10
    jge     .visc_next
    
    movsd   -1784(%rsp, %r10, 8), %xmm0   /* C_A[i] */
    movsd   -1736(%rsp, %r10, 8), %xmm1   /* C_B[i] */
    subsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0
    
    mov     %r11, %rax
    imul    $5, %rax
    add     %r10, %rax
    movsd   (%rbx, %rax, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbx, %rax, 8)
    
    inc     %r10
    jmp     .visc_add
    
.visc_next:
    inc     %r11
    jmp     .visc_loop
    
.cleanup:
    add     %rax, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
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
.val_3:          .double 3.0
.val_4:          .double 4.0
.val_5:          .double 5.0
.val_6:          .double 6.0
.val_7:          .double 7.0
.val_11:         .double 11.0
.val_13_12:      .double 1.083333333333
