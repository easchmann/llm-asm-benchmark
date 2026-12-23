.globl jacobi2d

jacobi2d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
    cmp $3, %r13
    jl .done
    cmp $1, %r12
    jl .done
    
    movsd .const_0_2(%rip), %xmm0
    
.tstep_loop:
    mov $1, %r8
.loop_i_b:
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %r8
    jg .phase2
    
    mov $1, %r9
.loop_j_b:
    cmp %rax, %r9
    jg .next_i_b
    
    mov %r8, %r10
    imul %r13, %r10
    add %r9, %r10
    
    movsd (%r14, %r10, 8), %xmm1
    
    mov %r10, %rbx
    sub $1, %rbx
    movsd (%r14, %rbx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mov %r10, %rbx
    add $1, %rbx
    movsd (%r14, %rbx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mov %r8, %rbx
    add $1, %rbx
    imul %r13, %rbx
    add %r9, %rbx
    movsd (%r14, %rbx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mov %r8, %rbx
    sub $1, %rbx
    imul %r13, %rbx
    add %r9, %rbx
    movsd (%r14, %rbx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mulsd %xmm0, %xmm1
    
    movsd %xmm1, (%r15, %r10, 8)
    
    add $1, %r9
    jmp .loop_j_b
    
.next_i_b:
    add $1, %r8
    jmp .loop_i_b
    
.phase2:
    mov $1, %r8
.loop_i_a:
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %r8
    jg .next_tstep
    
    mov $1, %r9
.loop_j_a:
    cmp %rax, %r9
    jg .next_i_a
    
    mov %r8, %r10
    imul %r13, %r10
    add %r9, %r10
    
    movsd (%r15, %r10, 8), %xmm1
    
    mov %r10, %rbx
    sub $1, %rbx
    movsd (%r15, %rbx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mov %r10, %rbx
    add $1, %rbx
    movsd (%r15, %rbx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mov %r8, %rbx
    add $1, %rbx
    imul %r13, %rbx
    add %r9, %rbx
    movsd (%r15, %rbx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mov %r8, %rbx
    sub $1, %rbx
    imul %r13, %rbx
    add %r9, %rbx
    movsd (%r15, %rbx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    mulsd %xmm0, %xmm1
    
    movsd %xmm1, (%r14, %r10, 8)
    
    add $1, %r9
    jmp .loop_j_a
    
.next_i_a:
    add $1, %r8
    jmp .loop_i_a
    
.next_tstep:
    sub $1, %r12
    jg .tstep_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.const_0_2:
    .double 0.2
