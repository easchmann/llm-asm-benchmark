.section .rodata
.align 8
const_half: .double 0.5
const_neg_tenth: .double -0.1
const_abs_mask: .quad 0x7FFFFFFFFFFFFFFF

.text
.globl spark_shockdetect
.type spark_shockdetect, @function

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    sub $16, %rsp
    
    movsd %xmm0, -16(%rbp)      /* store tiny */
    xor %r8, %r8                /* i = 0 */
    
.loop:
    cmp %r8, %rdi
    jge .exit
    
    /* Byte offsets for cells i-1, i, i+1 */
    lea 1(%r8), %r9
    imul $56, %r9
    lea -56(%r9), %r10
    lea 56(%r9), %r11
    
    /* Load pressures (offset 32) */
    movsd 32(%rsi, %r10), %xmm1
    movsd 32(%rsi, %r9), %xmm2
    movsd 32(%rsi, %r11), %xmm3
    
    /* Load densities (offset 0) */
    movsd (%rsi, %r10), %xmm4
    movsd (%rsi, %r9), %xmm5
    movsd (%rsi, %r11), %xmm6
    
    /* Load velocities (offset 8) */
    movsd 8(%rsi, %r10), %xmm7
    movsd 8(%rsi, %r9), %xmm8
    movsd 8(%rsi, %r11), %xmm9
    
    /* Load gammas (offset 40) */
    movsd 40(%rsi, %r10), %xmm10
    movsd 40(%rsi, %r9), %xmm11
    movsd 40(%rsi, %r11), %xmm12
    
    /* Min pressure */
    movsd %xmm1, %xmm13
    minsd %xmm2, %xmm13
    minsd %xmm3, %xmm13
    
    /* Condition 1: |p[i+1] - p[i-1]| >= min_p */
    movsd %xmm3, %xmm14
    subsd %xmm1, %xmm14
    
    lea const_abs_mask(%rip), %rax
    movq (%rax), %r12
    movq %r12, %xmm15
    andpd %xmm15, %xmm14
    
    comisd %xmm13, %xmm14
    jbe .shock_fail
    
    /* Compute sound speeds */
    movsd -16(%rbp), %xmm0
    
    movsd %xmm4, %xmm14
    maxsd %xmm0, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm1, %xmm15
    divsd %xmm14, %xmm15
    sqrtsd %xmm15, %xmm15
    
    movsd %xmm5, %xmm14
    maxsd %xmm0, %xmm14
    movsd %xmm11, %xmm1
    mulsd %xmm2, %xmm1
    divsd %xmm14, %xmm1
    sqrtsd %xmm1, %xmm1
    
    movsd %xmm6, %xmm14
    maxsd %xmm0, %xmm14
    movsd %xmm12, %xmm2
    mulsd %xmm3, %xmm2
    divsd %xmm14, %xmm2
    sqrtsd %xmm2, %xmm2
    
    /* Min sound speed */
    movsd %xmm15, %xmm14
    minsd %xmm1, %xmm14
    minsd %xmm2, %xmm14
    
    /* Condition 2: 0.5*(u[i+1]-u[i-1]) <= -0.1*min_c */
    movsd %xmm9, %xmm1
    subsd %xmm7, %xmm1
    lea const_half(%rip), %rax
    mulsd (%rax), %xmm1
    
    movsd %xmm14, %xmm2
    lea const_neg_tenth(%rip), %rax
    mulsd (%rax), %xmm2
    
    comisd %xmm2, %xmm1
    ja .shock_fail
    
    mov $1, %r12
    jmp .shock_store
    
.shock_fail:
    xor %r12, %r12
    
.shock_store:
    mov %r12, (%rdx, %r8, 8)
    inc %r8
    jmp .loop
    
.exit:
    add $16, %rsp
    pop %r12
    pop %rbx
    pop %rbp
    ret
