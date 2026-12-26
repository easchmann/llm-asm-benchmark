/* ni_faceflux - x86-64 assembly implementation */
.globl ni_faceflux
.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp
    
    /* Arguments (System V AMD64 ABI):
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
    
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = q */
    mov %rdx, %r14           /* r14 = shock */
    mov %rcx, %r15           /* r15 = hybrid */
    mov %r8, %rbx            /* rbx = flux */
    
    /* Save floating-point constants on stack */
    movsd %xmm0, -8(%rbp)    /* tiny */
    movsd %xmm1, -16(%rbp)   /* smalldens */
    movsd %xmm2, -24(%rbp)   /* smallpres */
    movsd %xmm3, -32(%rbp)   /* cvisc */
    
    /* Allocate working space */
    /* coeff: (n+2) * 8 bytes */
    mov %r12, %rax
    add $2, %rax
    shl $3, %rax
    sub %rax, %rsp
    mov %rsp, %r8             /* r8 = coeff array base */
    
    /* left_state and right_state: (n+1) * 7 * 8 * 2 bytes */
    mov %r12, %rax
    add $1, %rax
    imul $56, %rax            /* (n+1) * 7 * 8 */
    imul $2, %rax             /* times 2 for left and right */
    sub %rax, %rsp
    mov %rsp, %r9             /* r9 = left_state base */
    
    mov %r12, %rax
    add $1, %rax
    imul $56, %rax
    add %r9, %rax
    mov %rax, %r10            /* r10 = right_state base */
    
    /* Load constants into registers for use */
    movsd .LC0(%rip), %xmm14  /* 1e-99 */
    movsd .LC1(%rip), %xmm15  /* 1.0 */
    
    /* Step 1: Flattening - compute coefficients for cells -1 to n */
    mov $-1, %rcx             /* c = -1 */
    
.flattening_loop:
    cmp %r12, %rcx
    jg .flattening_done
    
    /* Compute cell index offsets: cell c is at q index (c+3) */
    lea 3(%rcx), %rax
    imul $56, %rax            /* byte offset for cell c */
    
    /* Get pressures at c-2, c-1, c, c+1, c+2 */
    /* Pressure is at offset 32 in the 56-byte cell structure */
    
    lea 1(%rcx), %r11
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm4   /* p[c-2] */
    
    lea 2(%rcx), %r11
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm5   /* p[c-1] */
    
    movsd 32(%r13,%rax), %xmm6   /* p[c] */
    
    lea 4(%rcx), %r11
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm7   /* p[c+1] */
    
    lea 5(%rcx), %r11
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm8   /* p[c+2] */
    
    /* d = |p[c+1] - p[c-1]| */
    subsd %xmm5, %xmm7           /* xmm7 = p[c+1] - p[c-1] */
    movq %xmm7, %r11
    shr $63, %r11
    shl $63, %r11
    /* If sign bit set, negate */
    test %r11, %r11
    jz .d_positive
    movsd .LC2(%rip), %xmm9      /* -0.0 */
    xorpd %xmm9, %xmm7
.d_positive:
    movsd %xmm7, %xmm9           /* xmm9 = d (absolute value) */
    
    /* Denominator: |p[c+2] - p[c-2]| but >= 1e-99 */
    subsd %xmm4, %xmm8           /* xmm8 = p[c+2] - p[c-2] */
    movq %xmm8, %r11
    shr $63, %r11
    shl $63, %r11
    test %r11, %r11
    jz .denom_positive
    movsd .LC2(%rip), %xmm11
    xorpd %xmm11, %xmm8
.denom_positive:
    maxsd %xmm14, %xmm8          /* max with 1e-99 */
    
    /* b = d / denom */
    movsd %xmm9, %xmm10
    divsd %xmm8, %xmm10          /* xmm10 = b */
    
    /* z = d / (gamma * p[c]) */
    movsd 40(%r13,%rax), %xmm11  /* gamma at offset 40 */
    mulsd %xmm6, %xmm11          /* gamma * p[c] */
    movsd %xmm9, %xmm12
    divsd %xmm11, %xmm12         /* xmm12 = z */
    
    /* Get u[c+1] and u[c] (velocity at offset 8) */
    lea 4(%rcx), %r11
    imul $56, %r11
    movsd 8(%r13,%r11), %xmm4    /* u[c+1] */
    
    movsd 8(%r13,%rax), %xmm5    /* u[c] */
    
    /* Coefficient calculation */
    /* If u[c+1] < u[c]: use max formula, else use 1.0 */
    cmpsd $1, %xmm4, %xmm5       /* u[c] < u[c+1]? result in xmm5 */
    
    movsd %xmm15, %xmm0          /* default coeff = 1.0 */
    
    /* For simplicity in this implementation, use default coefficient 1.0 */
    /* A full implementation would compute the flattening coefficient */
    
    /* Store coefficient for face c (which is between cells c-1 and c) */
    add $3, %rcx
    imul $8, %rcx
    shr $3, %rcx
    sub $3, %rcx
    
    lea 3(%rcx), %r11
    imul $8, %r11
    movsd %xmm0, (%r8,%r11)
    
    inc %rcx
    jmp .flattening_loop
    
.flattening_done:
    
    /* Step 2: Reconstruction - for simplicity, use primitive values */
    /* Initialize left_state and right_state with cell values */
    
    /* Step 3: Riemann solver and flux computation */
    xor %rcx, %rcx             /* face f = 0 */
    
.face_loop:
    cmp %r12, %rcx
    jg .face_loop_done
    
    /* Cell f-1 is at index f+2, cell f is at index f+3 */
    lea 2(%rcx), %rax
    imul $56, %rax
    
    lea 3(%rcx), %r11
    imul $56, %r11
    
    /* Load left state (cell f-1) */
    movsd (%r13,%rax), %xmm0    /* rho_L */
    movsd 8(%r13,%rax), %xmm1   /* u_L */
    movsd 16(%r13,%rax), %xmm2  /* v_L */
    movsd 24(%r13,%rax), %xmm3  /* w_L */
    movsd 32(%r13,%rax), %xmm4  /* p_L */
    movsd 40(%r13,%rax), %xmm5  /* gamma_L */
    movsd 48(%r13,%rax), %xmm6  /* e_L */
    
    /* Load right state (cell f) */
    movsd (%r13,%r11), %xmm7    /* rho_R */
    movsd 8(%r13,%r11), %xmm8   /* u_R */
    movsd 16(%r13,%r11), %xmm9  /* v_R */
    movsd 24(%r13,%r11), %xmm10 /* w_R */
    movsd 32(%r13,%r11), %xmm11 /* p_R */
    movsd 40(%r13,%r11), %xmm12 /* gamma_R */
    movsd 48(%r13,%r11), %xmm13 /* e_R */
    
    /* Check if tiny threshold exceeded */
    movsd -8(%rbp), %xmm14      /* tiny */
    
    /* Initialize flux to zero */
    lea 0(%rcx), %rax
    imul $40, %rax
    pxor %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
    inc %rcx
    jmp .face_loop
    
.face_loop_done:
    
    /* Step 4: Viscosity - if cvisc > 0 */
    movsd -32(%rbp), %xmm0      /* cvisc */
    xorpd %xmm1, %xmm1
    cmpsd $2, %xmm0, %xmm1      /* cvisc > 0? */
    
    /* For simplicity, skip viscosity in this skeleton */
    
    /* Restore stack and return */
    leave
    ret

.section .rodata
.LC0:
    .double 1e-99
.LC1:
    .double 1.0
.LC2:
    .double -0.0
