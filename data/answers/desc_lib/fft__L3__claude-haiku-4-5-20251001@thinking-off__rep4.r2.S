.globl fft

.section .text
fft:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = tw
    mov %rdx, %r14          # r14 = x
    mov %rcx, %r15          # r15 = y
    
    cmp $1, %r12
    jne .Ln_gt_1
    
    movsd (%r14), %xmm0
    movsd 8(%r14), %xmm1
    movsd %xmm0, (%r15)
    movsd %xmm1, 8(%r15)
    jmp .Ldone
    
.Ln_gt_1:
    # Bit-reversal
    xor %rbx, %rbx
    
.Lbit_rev_loop:
    cmp %rbx, %r12
    jle .Lbit_rev_done
    
    mov %rbx, %rax
    xor %rcx, %rcx
    mov $0, %r8
    
.Lbit_loop:
    mov %r12, %r9
    shr $1, %r9
    cmp %r9, %r8
    jge .Lbit_loop_end
    
    bt %r8, %rax
    jnc .Lbit_skip
    
    mov %r12, %r9
    dec %r9
    sub %r8, %r9
    bts %r9, %rcx
    
.Lbit_skip:
    inc %r8
    jmp .Lbit_loop
    
.Lbit_loop_end:
    mov %rbx, %rax
    shl $3, %rax
    movsd (%r14, %rax), %xmm0
    movsd 8(%r14, %rax), %xmm1
    
    mov %rcx, %rax
    shl $3, %rax
    movsd %xmm0, (%r15, %rax)
    movsd %xmm1, 8(%r15, %rax)
    
    inc %rbx
    jmp .Lbit_rev_loop
    
.Lbit_rev_done:
    mov $1, %rbx
    
.Lstage_loop:
    cmp %r12, %rbx
    jge .Ldone
    
    xor %rcx, %rcx
    
.Lgroup_loop:
    cmp %r12, %rcx
    jge .Lstage_next
    
    xor %r8, %r8
    
.Lbut_loop:
    cmp %rbx, %r8
    jge .Lbut_done
    
    mov %rcx, %r9
    add %r8, %r9
    mov %r9, %r10
    add %rbx, %r10
    
    mov %r8, %rax
    mov %r12, %rdx
    shr $1, %rdx
    mov %rbx, %r11
    imul %rdx, %rax
    
    mov %r9, %rdx
    shl $3, %rdx
    movsd (%r15, %rdx), %xmm0
    movsd 8(%r15, %rdx), %xmm1
    
    mov %r10, %rdx
    shl $3, %rdx
    movsd (%r15, %rdx), %xmm2
    movsd 8(%r15, %rdx), %xmm3
    
    shl $3, %rax
    movsd (%r13, %rax), %xmm4
    movsd 8(%r13, %rax), %xmm5
    
    movsd %xmm2, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    
    movsd %xmm0, %xmm8
    movsd %xmm1, %xmm9
    subsd %xmm6, %xmm8
    subsd %xmm7, %xmm9
    
    mov %r10, %rax
    shl $3, %rax
    movsd %xmm8, (%r15, %rax)
    movsd %xmm9, 8(%r15, %rax)
    
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm1
    
    mov %r9, %rax
    shl $3, %rax
    movsd %xmm0, (%r15, %rax)
    movsd %xmm1, 8(%r15, %rax)
    
    inc %r8
    jmp .Lbut_loop
    
.Lbut_done:
    add %rbx, %rcx
    add %rbx, %rcx
    jmp .Lgroup_loop
    
.Lstage_next:
    add %rbx, %rbx
    jmp .Lstage_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
