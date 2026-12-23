.globl spark_shockdetect
.text

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = q */
    movsd %xmm0, -8(%rbp)    /* tiny on stack */
    mov %rdx, %r14           /* r14 = shock */
    
    /* Allocate space for c array: (n+2) doubles */
    mov %r12, %rax
    add $2, %rax
    imul $8, %rax
    sub %rax, %rsp
    mov %rsp, %r15           /* r15 = c array */
    
    /* First pass: compute c[j] for j = -1 to n */
    mov $-1, %r8
    
.loop_c:
    cmp %r12, %r8
    jg .end_loop_c
    
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm1
    movsd 32(%r13,%rax), %xmm2
    movsd 40(%r13,%rax), %xmm3
    
    movsd -8(%rbp), %xmm4
    maxsd %xmm1, %xmm4
    
    mulsd %xmm2, %xmm3
    divsd %xmm4, %xmm3
    sqrtsd %xmm3, %xmm3
    
    mov %r8, %rax
    add $1, %rax
    movsd %xmm3, (%r15,%rax,8)
    
    inc %r8
    jmp .loop_c
    
.end_loop_c:
    
    /* Second pass: compute shock[i] for i = 0 to n-1 */
    xor %r8, %r8
    
.loop_shock:
    cmp %r12, %r8
    jge .end_loop_shock
    
    mov %r8, %r9
    sub $1, %r9
    add $1, %r9
    imul $56, %r9
    
    mov %r8, %r10
    add $1, %r10
    imul $56, %r10
    
    mov %r8, %r11
    add $2, %r11
    imul $56, %r11
    
    movsd 32(%r13,%r9), %xmm1
    movsd 32(%r13,%r10), %xmm2
    movsd 32(%r13,%r11), %xmm3
    
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1
    
    mov %r8, %rax
    movsd (%r15,%rax,8), %xmm4
    mov %r8, %rax
    add $1, %rax
    movsd (%r15,%rax,8), %xmm5
    mov %r8, %rax
    add $2, %rax
    movsd (%r15,%rax,8), %xmm6
    
    minsd %xmm5, %xmm4
    minsd %xmm6, %xmm4
    
    movsd 8(%r13,%r9), %xmm7
    movsd 8(%r13,%r11), %xmm8
    
    subsd %xmm7, %xmm8
    mulsd .LC0(%rip), %xmm8
    
    movsd 32(%r13,%r11), %xmm3
    subsd 32(%r13,%r9), %xmm3
    mulsd .LC0(%rip), %xmm3
    
    /* Compute absolute value of xmm3 */
    movsd .LC2(%rip), %xmm9
    andpd %xmm9, %xmm3
    
    movsd .LC0(%rip), %xmm10
    mulsd %xmm1, %xmm10
    
    comisd %xmm10, %xmm3
    jb .shock_zero
    
    movsd .LC1(%rip), %xmm11
    mulsd %xmm4, %xmm11
    xorpd %xmm12, %xmm12
    subsd %xmm11, %xmm12
    
    comisd %xmm8, %xmm12
    jb .shock_zero
    
    mov $1, %rax
    jmp .shock_store
    
.shock_zero:
    xor %rax, %rax
    
.shock_store:
    mov %rax, (%r14,%r8,8)
    
    inc %r8
    jmp .loop_shock
    
.end_loop_shock:
    
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.LC0:
    .double 0.5
.LC1:
    .double 0.1
.LC2:
    .quad 0x7fffffffffffffff
