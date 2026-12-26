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
    push %rbx
    sub $24, %rsp
    
    mov %rdx, %rbx                /* rbx = shock array */
    movsd %xmm0, -16(%rbp)        /* store tiny on stack */
    xor %r8, %r8                  /* i = 0 */
    
.loop:
    cmp %r8, %rdi
    jge .exit
    
    /* Calculate array indices for cells i-1, i, i+1 in guard cell coords */
    mov %r8, %r9
    add $1, %r9                   /* r9 = cell index i in guard coords */
    lea -1(%r9), %r10             /* r10 = cell index i-1 */
    lea 1(%r9), %r11              /* r11 = cell index i+1 */
    
    /* Multiply by 7 doubles (56 bytes) per cell */
    imul $56, %r10                /* r10 = byte offset for cell i-1 */
    imul $56, %r9                 /* r9 = byte offset for cell i */
    imul $56, %r11                /* r11 = byte offset for cell i+1 */
    
    /* Load pressures (offset 32 in cell structure) */
    movsd 32(%rsi, %r10), %xmm1   /* p[i-1] */
    movsd 32(%rsi, %r9), %xmm2    /* p[i] */
    movsd 32(%rsi, %r11), %xmm3   /* p[i+1] */
    
    /* Find minimum pressure */
    movsd %xmm1, %xmm4
    minsd %xmm2, %xmm4
    minsd %xmm3, %xmm4            /* xmm4 = min pressure */
    
    /* Condition 1: 0.5*|p[i+1] - p[i-1]| >= 0.5*min_p */
    /* Equivalent to: |p[i+1] - p[i-1]| >= min_p */
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5            /* xmm5 = p[i+1] - p[i-1] */
    
    /* Get absolute value using sign mask */
    movsd const_sign_mask(%rip), %xmm6
    andpd %xmm6, %xmm5
    xorpd %xmm5, %xmm5            /* Clear xmm5 to get all 1s in sign bits */
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5            /* xmm5 = p[i+1] - p[i-1] */
    
    /* Compute absolute value */
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7            /* xmm7 = -(p[i+1] - p[i-1]) */
    maxsd %xmm5, %xmm7            /* xmm7 = |p[i+1] - p[i-1]| */
    
    /* Check: |p[i+1] - p[i-1]| >= min_p */
    comisd %xmm4, %xmm7
    jb .shock_fail
    
    /* Load densities (offset 0) */
    movsd (%rsi, %r10), %xmm1     /* rho[i-1] */
    movsd (%rsi, %r9), %xmm2      /* rho[i] */
    movsd (%rsi, %r11), %xmm3     /* rho[i+1] */
    
    /* Load gammas (offset 40) */
    movsd 40(%rsi, %r10), %xmm4   /* gamma[i-1] */
    movsd 40(%rsi, %r9), %xmm5    /* gamma[i] */
    movsd 40(%rsi, %r11), %xmm6   /* gamma[i+1] */
    
    /* Load pressures again for sound speed calculation */
    movsd 32(%rsi, %r10), %xmm7   /* p[i-1] */
    movsd 32(%rsi, %r9), %xmm8    /* p[i] */
    movsd 32(%rsi, %r11), %xmm9   /* p[i+1] */
    
    movsd -16(%rbp), %xmm10       /* tiny */
    
    /* Compute sound speeds: c = sqrt(gamma * p / max(rho, tiny)) */
    /* For cell i-1 */
    movsd %xmm1, %xmm11
    maxsd %xmm10, %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm4, %xmm12
    divsd %xmm11, %xmm12
    sqrtsd %xmm12, %xmm12         /* xmm12 = c[i-1] */
    
    /* For cell i */
    movsd %xmm2, %xmm11
    maxsd %xmm10, %xmm11
    movsd %xmm8, %xmm13
    mulsd %xmm5, %xmm13
    divsd %xmm11, %xmm13
    sqrtsd %xmm13, %xmm13         /* xmm13 = c[i] */
    
    /* For cell i+1 */
    movsd %xmm3, %xmm11
    maxsd %xmm10, %xmm11
    movsd %xmm9, %xmm14
    mulsd %xmm6, %xmm14
    divsd %xmm11, %xmm14
    sqrtsd %xmm14, %xmm14         /* xmm14 = c[i+1] */
    
    /* Find minimum sound speed */
    movsd %xmm12, %xmm11
    minsd %xmm13, %xmm11
    minsd %xmm14, %xmm11          /* xmm11 = min sound speed */
    
    /* Load velocities (offset 8) */
    movsd 8(%rsi, %r10), %xmm1    /* u[i-1] */
    movsd 8(%rsi, %r11), %xmm2    /* u[i+1] */
    
    /* Condition 2: 0.5*(u[i+1] - u[i-1]) <= -0.1*min_c */
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3            /* u[i+1] - u[i-1] */
    
    movsd const_half(%rip), %xmm4
    mulsd %xmm4, %xmm3            /* 0.5 * (u[i+1] - u[i-1]) */
    
    movsd const_neg_tenth(%rip), %xmm5
    movsd %xmm11, %xmm6
    mulsd %xmm5, %xmm6            /* -0.1 * min_c */
    
    /* Check: 0.5*(u[i+1] - u[i-1]) <= -0.1*min_c */
    comisd %xmm6, %xmm3
    ja .shock_fail
    
    /* Both conditions satisfied */
    mov $1, %eax
    mov %eax, (%rbx, %r8, 8)
    jmp .shock_next
    
.shock_fail:
    movl $0, (%rbx, %r8, 8)
    
.shock_next:
    inc %r8
    jmp .loop
    
.exit:
    add $24, %rsp
    pop %rbx
    pop %rbp
    ret
