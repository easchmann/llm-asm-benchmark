.globl heat3d
.type heat3d, @function

heat3d:
    test %rdi, %rdi
    jle .done
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
    lea -1(%r13), %r8
    
    mov %r13, %rdi
    imul %r13, %rdi
    
    movsd .LC0(%rip), %xmm15
    movsd .LC1(%rip), %xmm14
    
.tstep_loop:
    mov $1, %rbx
    
.p1_i:
    cmp %r8, %rbx
    jge .p1_done
    
    mov $1, %r9
    
.p1_j:
    cmp %r8, %r9
    jge .p1_i_next
    
    mov %rbx, %r10
    imul %r13, %r10
    add %r9, %r10
    imul %r13, %r10
    
    mov $1, %r11
    
.p1_k:
    cmp %r8, %r11
    jge .p1_j_next
    
    mov %r10, %rax
    add %r11, %rax
    
    movsd (%r14,%rax,8), %xmm0
    
    mov %rax, %rcx
    add %rdi, %rcx
    movsd (%r14,%rcx,8), %xmm1
    
    mov %rax, %rcx
    sub %rdi, %rcx
    movsd (%r14,%rcx,8), %xmm2
    
    mov %rax, %rcx
    add %r13, %rcx
    movsd (%r14,%rcx,8), %xmm3
    
    mov %rax, %rcx
    sub %r13, %rcx
    movsd (%r14,%rcx,8), %xmm4
    
    mov %rax, %rcx
    add $1, %rcx
    movsd (%r14,%rcx,8), %xmm5
    
    mov %rax, %rcx
    sub $1, %rcx
    movsd (%r14,%rcx,8), %xmm6
    
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    mulsd %xmm15, %xmm1
    
    movsd %xmm0, %xmm2
    mulsd %xmm14, %xmm2
    addsd %xmm2, %xmm1
    
    movsd %xmm1, (%r15,%rax,8)
    
    inc %r11
    jmp .p1_k
    
.p1_j_next:
    inc %r9
    jmp .p1_j
    
.p1_i_next:
    inc %rbx
    jmp .p1_i
    
.p1_done:
    
    mov $1, %rbx
    
.p2_i:
    cmp %r8, %rbx
    jge .p2_done
    
    mov $1, %r9
    
.p2_j:
    cmp %r8, %r9
    jge .p2_i_next
    
    mov %rbx, %r10
    imul %r13, %r10
    add %r9, %r10
    imul %r13, %r10
    
    mov $1, %r11
    
.p2_k:
    cmp %r8, %r11
    jge .p2_j_next
    
    mov %r10, %rax
    add %r11, %rax
    
    movsd (%r15,%rax,8), %xmm0
    
    mov %rax, %rcx
    add %rdi, %rcx
    movsd (%r15,%rcx,8), %xmm1
    
    mov %rax, %rcx
    sub %rdi, %rcx
    movsd (%r15,%rcx,8), %xmm2
    
    mov %rax, %rcx
    add %r13, %rcx
    movsd (%r15,%rcx,8), %xmm3
    
    mov %rax, %rcx
    sub %r13, %rcx
    movsd (%r15,%rcx,8), %xmm4
    
    mov %rax, %rcx
    add $1, %rcx
    movsd (%r15,%rcx,8), %xmm5
    
    mov %rax, %rcx
    sub $1, %rcx
    movsd (%r15,%rcx,8), %xmm6
    
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    mulsd %xmm15, %xmm1
    
    movsd %xmm0, %xmm2
    mulsd %xmm14, %xmm2
    addsd %xmm2, %xmm1
    
    movsd %xmm1, (%r14,%rax,8)
    
    inc %r11
    jmp .p2_k
    
.p2_j_next:
    inc %r9
    jmp .p2_j
    
.p2_i_next:
    inc %rbx
    jmp .p2_i
    
.p2_done:
    
    dec %r12
    jnz .tstep_loop
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.done:
    ret

.section .rodata
.align 8
.LC0:
    .double 0.125
.align 8
.LC1:
    .double 0.25
