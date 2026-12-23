.data
.align 8
const_0_5: .double 0.5
const_neg0_1: .double -0.1

.text
.globl spark_shockdetect

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    mov %rdi, %r12           /* n */
    mov %rsi, %r13           /* q */
    movsd %xmm0, (%rsp)      /* tiny */
    mov %rdx, %r14           /* shock */
    
    xor %r15, %r15           /* i = 0 */
    
.loop_i:
    cmp %r12, %r15
    jge .done
    
    /* Calculate base indices for cells i-1, i, i+1 */
    mov %r15, %rax
    dec %rax
    add $1, %rax             /* i */
    imul $56, %rax           /* 7*8*i */
    
    mov %r15, %rbx
    add $1, %rbx             /* i+1 */
    imul $56, %rbx           /* 7*8*(i+1) */
    
    mov %r15, %rcx
    add $2, %rcx             /* i+2 */
    imul $56, %rcx           /* 7*8*(i+2) */
    
    movsd (%rsp), %xmm15     /* tiny */
    
    /* Load densities */
    movsd (%r13, %rax), %xmm0      /* rho_{i-1} */
    movsd (%r13, %rbx), %xmm1      /* rho_i */
    movsd (%r13, %rcx), %xmm2      /* rho_{i+1} */
    
    /* Load x-velocities */
    movsd 8(%r13, %rax), %xmm3     /* u_{i-1} */
    movsd 8(%r13, %rcx), %xmm4     /* u_{i+1} */
    
    /* Load pressures */
    movsd 32(%r13, %rax), %xmm5    /* p_{i-1} */
    movsd 32(%r13, %rbx), %xmm6    /* p_i */
    movsd 32(%r13, %rcx), %xmm7    /* p_{i+1} */
    
    /* Load gammas */
    movsd 40(%r13, %rax), %xmm8    /* gamma_{i-1} */
    movsd 40(%r13, %rbx), %xmm9    /* gamma_i */
    movsd 40(%r13, %rcx), %xmm10   /* gamma_{i+1} */
    
    /* Compute c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny)) */
    movsd %xmm0, %xmm11
    maxsd %xmm15, %xmm11
    movsd %xmm8, %xmm12
    mulsd %xmm5, %xmm12
    divsd %xmm11, %xmm12
    sqrtsd %xmm12, %xmm12
    
    /* Compute c_i = sqrt(gamma_i * p_i / max(rho_i, tiny)) */
    movsd %xmm1, %xmm11
    maxsd %xmm15, %xmm11
    movsd %xmm9, %xmm13
    mulsd %xmm6, %xmm13
    divsd %xmm11, %xmm13
    sqrtsd %xmm13, %xmm13
    
    /* Compute c_{i+1} = sqrt(gamma_{i+1} * p_{i+1} / max(rho_{i+1}, tiny)) */
    movsd %xmm2, %xmm11
    maxsd %xmm15, %xmm11
    movsd %xmm10, %xmm14
    mulsd %xmm7, %xmm14
    divsd %xmm11, %xmm14
    sqrtsd %xmm14, %xmm14
    
    /* p_min = min(p_{i-1}, p_i, p_{i+1}) */
    movsd %xmm5, %xmm0
    minsd %xmm6, %xmm0
    minsd %xmm7, %xmm0
    
    /* c_min = min(c_{i-1}, c_i, c_{i+1}) */
    movsd %xmm12, %xmm1
    minsd %xmm13, %xmm1
    minsd %xmm14, %xmm1
    
    /* D_i = (1/2)(u_{i+1} - u_{i-1}) */
    movsd %xmm4, %xmm2
    subsd %xmm3, %xmm2
    movsd const_0_5(%rip), %xmm11
    mulsd %xmm11, %xmm2
    
    /* G_i = |(1/2)(p_{i+1} - p_{i-1})| */
    movsd %xmm7, %xmm3
    subsd %xmm5, %xmm3
    mulsd %xmm11, %xmm3
    movq $0x7FFFFFFFFFFFFFFF, %r11
    movq %r11, %xmm11
    andpd %xmm11, %xmm3
    
    /* threshold1 = 0.5 * p_min */
    movsd const_0_5(%rip), %xmm4
    mulsd %xmm0, %xmm4
    
    /* threshold2 = -0.1 * c_min */
    movsd const_neg0_1(%rip), %xmm5
    mulsd %xmm1, %xmm5
    
    /* Check: G_i >= 0.5*p_min? */
    ucomisd %xmm3, %xmm4
    setbe %al                /* al = 1 if xmm4 <= xmm3 */
    movzbl %al, %r11d
    
    /* Check: D_i <= -0.1*c_min? */
    ucomisd %xmm2, %xmm5
    setae %bl                /* bl = 1 if xmm5 >= xmm2 */
    movzbl %bl, %ebx
    
    and %ebx, %r11d
    
    /* Write 64-bit long to shock[i] */
    movslq %r11d, %r11       /* Sign-extend to 64-bit */
    mov %r11, (%r14, %r15, 8)
    
.next_i:
    inc %r15
    jmp .loop_i
    
.done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
