.globl fft

fft:
    cmp $1, %rdi
    jne .L_general
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret
    
.L_general:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
    xor %rax, %rax
    mov %r12, %rcx
    shl $1, %rcx
    
.L_copy:
    cmp %rcx, %rax
    jge .L_copy_end
    movsd (%r14, %rax, 8), %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    add $1, %rax
    jmp .L_copy
    
.L_copy_end:
    xor %r9, %r9
    mov %r12, %rax
    
.L_log2:
    cmp $1, %rax
    jle .L_log2_end
    shr $1, %rax
    add $1, %r9
    jmp .L_log2
    
.L_log2_end:
    mov $1, %r8
    
.L_stage:
    cmp %r9, %r8
    jg .L_stage_end
    
    mov $1, %r11
    mov %r8, %rax
    
.L_stride_loop:
    cmp $1, %rax
    jle .L_stride_end
    shl $1, %r11
    sub $1, %rax
    jmp .L_stride_loop
    
.L_stride_end:
    xor %r10, %r10
    
.L_group:
    cmp %r12, %r10
    jge .L_group_end
    
    xor %rcx, %rcx
    
.L_butterfly:
    cmp %r11, %rcx
    jge .L_butterfly_end
    
    mov %r10, %rax
    add %rcx, %rax
    mov %rax, %rbx
    add %r11, %rbx
    
    mov %r12, %rdx
    mov %r8, %rsi
    
.L_w_stride:
    cmp $0, %rsi
    jle .L_w_stride_end
    shr $1, %rdx
    sub $1, %rsi
    jmp .L_w_stride
    
.L_w_stride_end:
    imul %rcx, %rdx
    
    mov %rax, %rsi
    shl $1, %rsi
    movsd (%r15, %rsi, 8), %xmm0
    movsd 8(%r15, %rsi, 8), %xmm1
    
    mov %rbx, %rsi
    shl $1, %rsi
    movsd (%r15, %rsi, 8), %xmm2
    movsd 8(%r15, %rsi, 8), %xmm3
    
    mov %rdx, %rsi
    shl $1, %rsi
    movsd (%r13, %rsi, 8), %xmm4
    movsd 8(%r13, %rsi, 8), %xmm5
    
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
    addsd %xmm6, %xmm8
    movsd %xmm1, %xmm9
    addsd %xmm7, %xmm9
    
    mov %rax, %rsi
    shl $1, %rsi
    movsd %xmm8, (%r15, %rsi, 8)
    movsd %xmm9, 8(%r15, %rsi, 8)
    
    movsd %xmm0, %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm1, %xmm9
    subsd %xmm7, %xmm9
    
    mov %rbx, %rsi
    shl $1, %rsi
    movsd %xmm8, (%r15, %rsi, 8)
    movsd %xmm9, 8(%r15, %rsi, 8)
    
    add $1, %rcx
    jmp .L_butterfly
    
.L_butterfly_end:
    mov %r11, %rsi
    shl $1, %rsi
    add %rsi, %r10
    jmp .L_group
    
.L_group_end:
    add $1, %r8
    jmp .L_stage
    
.L_stage_end:
    xor %r8, %r8
    
.L_bitrev_loop:
    cmp %r12, %r8
    jge .L_bitrev_end
    
    mov %r8, %rax
    xor %rdx, %rdx
    xor %rsi, %rsi
    
.L_bitrev_compute:
    cmp %r9, %rsi
    jge .L_bitrev_compute_end
    mov %rax, %r10
    mov %rsi, %rcx
    shr %cl, %r10
    and $1, %r10
    shl $1, %rdx
    or %r10, %rdx
    add $1, %rsi
    jmp .L_bitrev_compute
    
.L_bitrev_compute_end:
    cmp %r8, %rdx
    jle .L_bitrev_loop_next
    
    mov %r8, %rax
    shl $1, %rax
    mov %rdx, %rcx
    shl $1, %rcx
    
    movsd (%r15, %rax, 8), %xmm0
    movsd (%r15, %rcx, 8), %xmm1
    movsd %xmm1, (%r15, %rax, 8)
    movsd %xmm0, (%r15, %rcx, 8)
    
    movsd 8(%r15, %rax, 8), %xmm0
    movsd 8(%r15, %rcx, 8), %xmm1
    movsd %xmm1, 8(%r15, %rax, 8)
    movsd %xmm0, 8(%r15, %rcx, 8)
    
.L_bitrev_loop_next:
    add $1, %r8
    jmp .L_bitrev_loop
    
.L_bitrev_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
