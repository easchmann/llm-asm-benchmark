.section .rodata
.align 8
const_eighth: .double 0.125

.text
.globl heat3d
heat3d:
    push %rbp
    mov %rsp, %rbp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %rbx          # rbx = tsteps
    mov %rsi, %r12          # r12 = n
    mov %rdx, %r13          # r13 = A
    mov %rcx, %r14          # r14 = B
    
    # Precompute strides in bytes
    mov %r12, %r8
    shl $3, %r8             # r8 = n*8
    
    mov %r12, %r9
    imul %r12, %r9
    shl $3, %r9             # r9 = n*n*8
    
    movsd const_eighth(%rip), %xmm7
    lea -2(%r12), %r10      # r10 = n-2
    xor %r11, %r11          # r11 = timestep counter
    
.Ltstep_loop:
    cmp %rbx, %r11
    jge .Ldone
    
    # PASS 1: Compute B from A
    mov $1, %r15
.Li_p1:
    cmp %r10, %r15
    jg .Ldone_pass1
    
    mov $1, %rcx
.Lj_p1:
    cmp %r10, %rcx
    jg .Ldone_j_p1
    
    mov $1, %rdx
.Lk_p1:
    cmp %r10, %rdx
    jg .Ldone_k_p1
    
    # Calculate base offset for A[i,j,k]
    mov %r15, %rax
    imul %r12, %rax
    add %rcx, %rax
    imul %r12, %rax
    add %rdx, %rax
    shl $3, %rax
    
    movsd (%r13, %rax), %xmm0
    
    # D_i using strides
    mov %rax, %rsi
    add %r9, %rsi
    movsd (%r13, %rsi), %xmm1
    mov %rax, %rsi
    sub %r9, %rsi
    movsd (%r13, %rsi), %xmm2
    addsd %xmm2, %xmm1
    movapd %xmm0, %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # D_j using strides
    mov %rax, %rsi
    add %r8, %rsi
    movsd (%r13, %rsi), %xmm2
    mov %rax, %rsi
    sub %r8, %rsi
    movsd (%r13, %rsi), %xmm3
    addsd %xmm3, %xmm2
    movapd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    
    # D_k using strides
    mov %rax, %rsi
    add $8, %rsi
    movsd (%r13, %rsi), %xmm3
    mov %rax, %rsi
    sub $8, %rsi
    movsd (%r13, %rsi), %xmm4
    addsd %xmm4, %xmm3
    movapd %xmm0, %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm3
    
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r14, %rax)
    
    inc %rdx
    jmp .Lk_p1
.Ldone_k_p1:
    inc %rcx
    jmp .Lj_p1
.Ldone_j_p1:
    inc %r15
    jmp .Li_p1
.Ldone_pass1:
    
    # PASS 2: Compute A from B
    mov $1, %r15
.Li_p2:
    cmp %r10, %r15
    jg .Ldone_pass2
    
    mov $1, %rcx
.Lj_p2:
    cmp %r10, %rcx
    jg .Ldone_j_p2
    
    mov $1, %rdx
.Lk_p2:
    cmp %r10, %rdx
    jg .Ldone_k_p2
    
    mov %r15, %rax
    imul %r12, %rax
    add %rcx, %rax
    imul %r12, %rax
    add %rdx, %rax
    shl $3, %rax
    
    movsd (%r14, %rax), %xmm0
    
    mov %rax, %rsi
    add %r9, %rsi
    movsd (%r14, %rsi), %xmm1
    mov %rax, %rsi
    sub %r9, %rsi
    movsd (%r14, %rsi), %xmm2
    addsd %xmm2, %xmm1
    movapd %xmm0, %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    mov %rax, %rsi
    add %r8, %rsi
    movsd (%r14, %rsi), %xmm2
    mov %rax, %rsi
    sub %r8, %rsi
    movsd (%r14, %rsi), %xmm3
    addsd %xmm3, %xmm2
    movapd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    
    mov %rax, %rsi
    add $8, %rsi
    movsd (%r14, %rsi), %xmm3
    mov %rax, %rsi
    sub $8, %rsi
    movsd (%r14, %rsi), %xmm4
    addsd %xmm4, %xmm3
    movapd %xmm0, %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm3
    
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r13, %rax)
    
    inc %rdx
    jmp .Lk_p2
.Ldone_k_p2:
    inc %rcx
    jmp .Lj_p2
.Ldone_j_p2:
    inc %r15
    jmp .Li_p2
.Ldone_pass2:
    
    inc %r11
    jmp .Ltstep_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
