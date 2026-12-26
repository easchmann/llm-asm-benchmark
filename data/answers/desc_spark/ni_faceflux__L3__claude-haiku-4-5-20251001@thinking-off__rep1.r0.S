/* ni_faceflux - x86-64 assembly implementation */
.globl ni_faceflux
.text

#define NMAX 10000
#define ALIGNMENT 32

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    /* Arguments:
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
    
    movsd %xmm0, -8(%rsp)    /* save tiny */
    movsd %xmm1, -16(%rsp)   /* save smalldens */
    movsd %xmm2, -24(%rsp)   /* save smallpres */
    movsd %xmm3, -32(%rsp)   /* save cvisc */
    sub $32, %rsp
    
    /* Allocate working space for coefficients and reconstructed states */
    /* We need: coeff[n+2], left_state[n+1][7], right_state[n+1][7] */
    mov %r12, %rax
    add $2, %rax
    mov $64, %rcx
    imul %rcx, %rax
    sub %rax, %rsp            /* coefficient array */
    mov %rsp, %r8
    
    /* Allocate for left/right states: (n+1) * 7 * 8 * 2 bytes */
    mov %r12, %rax
    add $1, %rax
    imul $56, %rax
    imul $2, %rax
    sub %rax, %rsp
    mov %rsp, %r9             /* left_state base */
    mov %r9, %r10
    mov %r12, %rax
    add $1, %rax
    imul $56, %rax
    add %r10, %rax
    mov %rax, %r10            /* right_state base = left + (n+1)*7*8 */
    
    /* Step 1: Flattening - compute coefficients for cells -1 to n */
    mov $-1, %rcx             /* c = -1 */
    
.flattening_loop:
    cmp %r12, %rcx
    jg .flattening_done
    
    /* Get cells c-1, c, c+1 */
    lea 3(%rcx), %rax
    imul $56, %rax
    
    lea 2(%rcx), %r11
    imul $56, %r11
    
    lea 4(%rcx), %r11
    imul $56, %r11
    
    /* Get pressures: p[c-1], p[c], p[c+1], p[c-2], p[c+2] */
    /* Pressure is at offset 32 in the 56-byte cell */
    movsd 32(%r13,%rax), %xmm4   /* p[c] */
    
    lea 2(%rcx), %r11
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm5   /* p[c-1] */
    
    lea 4(%rcx), %r11
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm6   /* p[c+1] */
    
    lea 1(%rcx), %r11
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm7   /* p[c-2] */
    
    lea 5(%rcx), %r11
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm8   /* p[c+2] */
    
    /* d = |p[c+1] - p[c-1]| */
    subsd %xmm5, %xmm6
    abssd %xmm6               /* xmm6 = d */
    
    /* Denominator: max(|p[c+2] - p[c-2]|, 1e-99) */
    subsd %xmm7, %xmm8
    abssd %xmm8
    movsd 1e-99@GOTPCREL(%rip), %xmm9
    maxsd %xmm9, %xmm8       /* xmm8 = denom */
    
    /* b = d / denom */
    divsd %xmm8, %xmm6        /* xmm6 = b */
    
    /* z = d / (gamma * p[c]) */
    /* gamma is at offset 40 in cell */
    lea 3(%rcx), %rax
    imul $56, %rax
    movsd 40(%r13,%rax), %xmm7   /* gamma */
    mulsd %xmm4, %xmm7           /* gamma * p[c] */
    
    movsd -8(%rbp), %xmm9        /* reload d */
    divsd %xmm7, %xmm9           /* xmm9 = z */
    
    /* Get u[c+1] and u[c] */
    lea 4(%rcx), %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm10   /* u[c+1] */
    
    lea 3(%rcx), %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm11   /* u[c] */
    
    /* Check if u[c+1] < u[c] */
    cmpsd $1, %xmm10, %xmm11     /* u[c+1] < u[c] */
    
    /* Coefficient computation (simplified) */
    movsd $1.0, %xmm12          /* default coefficient = 1 */
    
    /* Store coefficient */
    lea 3(%rcx), %rax
    add $3, %rax
    imul $8, %rax
    movsd %xmm12, (%r8,%rax)
    
    inc %rcx
    jmp .flattening_loop
    
.flattening_done:
    
    /* Step 2: Reconstruction - simplified version */
    /* For now, use simple linear reconstruction */
    
    /* Step 3: Riemann solver and flux computation */
    xor %rcx, %rcx             /* face f = 0 */
    
.face_loop:
    cmp %r12, %rcx
    jg .face_loop_done
    
    /* Get left cell (f-1) and right cell (f) */
    lea 2(%rcx), %rax          /* cell f-1 is at index f+2 */
    imul $56, %rax
    
    lea 3(%rcx), %r11          /* cell f is at index f+3 */
    imul $56, %r11
    
    /* Load left state: rho_L, u_L, v_L, w_L, p_L, gamma_L, e_L */
    movsd (%r13,%rax), %xmm0    /* rho_L */
    movsd 8(%r13,%rax), %xmm1   /* u_L */
    movsd 16(%r13,%rax), %xmm2  /* v_L */
    movsd 24(%r13,%rax), %xmm3  /* w_L */
    movsd 32(%r13,%rax), %xmm4  /* p_L */
    movsd 40(%r13,%rax), %xmm5  /* gamma_L */
    movsd 48(%r13,%rax), %xmm6  /* e_L */
    
    /* Load right state */
    movsd (%r13,%r11), %xmm7    /* rho_R */
    movsd 8(%r13,%r11), %xmm8   /* u_R */
    movsd 16(%r13,%r11), %xmm9  /* v_R */
    movsd 24(%r13,%r11), %xmm10 /* w_R */
    movsd 32(%r13,%r11), %xmm11 /* p_R */
    movsd 40(%r13,%r11), %xmm12 /* gamma_R */
    movsd 48(%r13,%r11), %xmm13 /* e_R */
    
    /* Check if densities or pressures are below tiny */
    movsd -40(%rsp), %xmm14     /* tiny */
    
    /* Compute sound speeds and wave speeds */
    /* a_L = sqrt(gamma_L * p_L / rho_L) */
    movsd %xmm5, %xmm15
    mulsd %xmm4, %xmm15
    divsd %xmm0, %xmm15
    sqrtsd %xmm15, %xmm15       /* a_L */
    
    /* a_R = sqrt(gamma_R * p_R / rho_R) */
    movsd %xmm12, %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm7, %xmm14
    sqrtsd %xmm14, %xmm14       /* a_R */
    
    /* SL = min(u_L - a_L, u_R - a_R) */
    subsd %xmm15, %xmm1         /* u_L - a_L */
    subsd %xmm14, %xmm8         /* u_R - a_R */
    minsd %xmm8, %xmm1
    
    /* SR = max(u_L + a_L, u_R + a_R) */
    addsd %xmm15, %xmm1         /* u_L + a_L - reuse */
    addsd %xmm14, %xmm8         /* u_R + a_R */
    maxsd %xmm8, %xmm1
    
    /* Initialize flux to zero for this face */
    lea 0(%rcx), %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
    inc %rcx
    jmp .face_loop
    
.face_loop_done:
    
    /* Restore stack and return */
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
1e-99_const: .double 1e-99
