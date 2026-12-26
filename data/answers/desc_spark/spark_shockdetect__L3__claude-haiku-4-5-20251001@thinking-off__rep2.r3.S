.section .rodata
.align 8
const_half: .double 0.5
const_neg_tenth: .double -0.1
const_sign_mask: .quad 0x8000000000000000

.text
.globl spark_shockdetect
.type spark_shockdetect, @function

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp
    
    /* Arguments: rdi=n, rsi=q, xmm0=tiny, rcx=shock */
    movsd %xmm0, -8(%rbp)         /* store tiny on stack */
    
    xor %r8, %r8                  /* i = 0 */
    
.loop:
    cmp %r8, %rdi
    jge .exit
    
    /* For cell i, we need guard indices i, i+1, i+2 */
    /* (corresponding to user cells i-1, i, i+1) */
    lea (%r8, 1), %r9             /* r9 = i+1 (guard index for cell i-1) */
    
    /* Multiply by 7 doubles (56 bytes) per cell */
    mov %r9, %r10
    imul $56, %r10                /* r10 = byte offset for cell i-1 */
    
    mov %r9, %r11
    inc %r11
    imul $56, %r11                /* r11 = byte offset for cell i */
    
    mov %r9, %r12
    add $2, %r12
    imul $56, %r12                /* r12 = byte offset for cell i+1 */
    
    /* Load pressures (offset 32 in cell structure) */
    movsd 32(%rsi, %r10), %xmm1   /* p[i-1] */
    movsd 32(%rsi, %r11), %xmm2   /* p[i] */
    movsd 32(%rsi, %r12), %xmm3   /* p[i+1] */
    
    /* Find minimum pressure */
    movsd %xmm1, %xmm4
    minsd %xmm2, %xmm4
    minsd %xmm3, %xmm4            /* xmm4 = min pressure */
    
    /* Condition 1: 0.5*|p[i+1] - p[i-1]| >= 0.5*min_p */
    /* Equivalent to: |p[i+1] - p[i-1]| >= min_p */
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5            /* xmm5 = p[i+1] - p[i-1] */
    
    /* Compute absolute value */
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6            /* xmm6 = -(p[i+1] - p[i-1]) */
    maxsd %xmm5, %xmm6            /* xmm6 = |p[i+1] - p[i-1]| */
    
    /* Check: |p[i+1] - p[i-1]| >= min_p */
    comisd %xmm4, %xmm6
    jb .shock_fail
    
    /* Load densities (offset 0) */
    movsd (%rsi, %r10), %xmm1     /* rho[i-1] */
    movsd (%rsi, %r11), %xmm2     /* rho[i] */
    movsd (%rsi, %r12), %xmm3     /* rho[i+1] */
    
    /* Load gammas (offset 40) */
    movsd 40(%rsi, %r10), %xmm7   /* gamma[i-1] */
    movsd 40(%rsi, %r11), %xmm8   /* gamma[i] */
    movsd 40(%rsi, %r12), %xmm9   /* gamma[i+1] */
    
    /* Load pressures again for sound speed calculation */
    movsd 32(%rsi, %r10), %xmm10  /* p[i-1] */
    movsd 32(%rsi, %r11), %xmm11  /* p[i] */
    movsd 32(%rsi, %r12), %xmm12  /* p[i+1] */
    
    movsd -8(%rbp), %xmm13        /* tiny */
    
    /* Compute sound speeds: c = sqrt(gamma * p / max(rho, tiny)) */
    /* For cell i-1 */
    movsd %xmm1, %xmm14
    maxsd %xmm13, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm7, %xmm15
    divsd %xmm14, %xmm15
    sqrtsd %xmm15, %xmm15         /* xmm15 = c[i-1] */
    
    /* For cell i */
    movsd %xmm2, %xmm14
    maxsd %xmm13, %xmm14
    movsd %xmm11, %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm14, %xmm0
    sqrtsd %xmm0, %xmm0           /* xmm0 = c[i] */
    
    /* For cell i+1 */
    movsd %xmm3, %xmm14
    maxsd %xmm13, %xmm14
    movsd %xmm12, %xmm4
    mulsd %xmm9, %xmm4
    divsd %xmm14, %xmm4
    sqrtsd %xmm4, %xmm4           /* xmm4 = c[i+1] */
    
    /* Find minimum sound speed */
    movsd %xmm15, %xmm5
    minsd %xmm0, %xmm5
    minsd %xmm4, %xmm5            /* xmm5 = min sound speed */
    
    /* Load velocities (offset 8) */
    movsd 8(%rsi, %r10), %xmm1    /* u[i-1] */
    movsd 8(%rsi, %r12), %xmm2    /* u[i+1] */
    
    /* Condition 2: 0.5*(u[i+1] - u[i-1]) <= -0.1*min_c */
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3            /* u[i+1] - u[i-1] */
    
    movsd const_half(%rip), %xmm6
    mulsd %xmm6, %xmm3            /* 0.5 * (u[i+1] - u[i-1]) */
    
    movsd const_neg_tenth(%rip), %xmm6
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7            /* -0.1 * min_c */
    
    /* Check: 0.5*(u[i+1] - u[i-1]) <= -0.1*min_c */
    comisd %xmm7, %xmm3
    ja .shock_fail
    
    /* Both conditions satisfied */
    mov $1, %eax
    mov %eax, (%rcx, %r8, 8)
    jmp .shock_next
    
.shock_fail:
    movl $0, (%rcx, %r8, 8)
    
.shock_next:
    inc %r8
    jmp .loop
    
.exit:
    add $16, %rsp
    pop %rbp
    ret
