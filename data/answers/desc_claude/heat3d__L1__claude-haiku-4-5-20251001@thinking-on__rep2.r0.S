.globl heat3d

heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = tsteps, rsi = n, rdx = A (pointer), rcx = B (pointer)
    
    test %rdi, %rdi
    jle .Ldone
    
    cmp $3, %rsi
    jl .Ldone
    
    # Precompute n*n
    mov %rsi, %rax
    imul %rsi, %rax
    
    # Precompute n-1 for loop bounds
    mov %rsi, %r11
    sub $1, %r11
    
    # Load constants
    movsd .Lconstant0(%rip), %xmm7
    movsd .Lconstant1(%rip), %xmm8
    
.Ltstep_loop:
    # Phase 1: B = f(A)
    mov $1, %r8
    
.Li_loop1:
    cmp %r11, %r8
    jge .Li_loop1_end
    
    mov %r8, %r12
    imul %rax, %r12
    
    mov $1, %r9
    
.Lj_loop1:
    cmp %r11, %r9
    jge .Lj_loop1_end
    
    mov %r12, %r13
    mov %r9, %rbx
    imul %rsi, %rbx
    add %rbx, %r13
    
    mov $1, %r10
    
.Lk_loop1:
    cmp %r11, %r10
    jge .Lk_loop1_end
    
    mov %r13, %r14
    add %r10, %r14
    
    movsd (%rdx, %r14, 8), %xmm0
    
    lea (%r14, %rax), %r15
    movsd (%rdx, %r15, 8), %xmm1
    
    mov %r14, %r15
    sub %rax, %r15
    movsd (%rdx, %r15, 8), %xmm2
    
    lea (%r14, %rsi), %r15
    movsd (%rdx, %r15, 8), %xmm3
    
    mov %r14, %r15
    sub %rsi, %r15
    movsd (%rdx, %r15, 8), %xmm4
    
    lea 1(%r14), %r15
    movsd (%rdx, %r15, 8), %xmm5
    
    mov %r14, %r15
    sub $1, %r15
    movsd (%rdx, %r15, 8), %xmm6
    
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    
    movsd %xmm0, %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    
    movsd %xmm1, (%rcx, %r14, 8)
    
    add $1, %r10
    jmp .Lk_loop1
    
.Lk_loop1_end:
    add $1, %r9
    jmp .Lj_loop1
    
.Lj_loop1_end:
    add $1, %r8
    jmp .Li_loop1
    
.Li_loop1_end:
    
    # Phase 2: A = f(B)
    mov $1, %r8
    
.Li_loop2:
    cmp %r11, %r8
    jge .Li_loop2_end
    
    mov %r8, %r12
    imul %rax, %r12
    
    mov $1, %r9
    
.Lj_loop2:
    cmp %r11, %r9
    jge .Lj_loop2_end
    
    mov %r12, %r13
    mov %r9, %rbx
    imul %rsi, %rbx
    add %rbx, %r13
    
    mov $1, %r10
    
.Lk_loop2:
    cmp %r11, %r10
    jge .Lk_loop2_end
    
    mov %r13, %r14
    add %r10, %r14
    
    movsd (%rcx, %r14, 8), %xmm0
    
    lea (%r14, %rax), %r15
    movsd (%rcx, %r15, 8), %xmm1
    
    mov %r14, %r15
    sub %rax, %r15
    movsd (%rcx, %r15, 8), %xmm2
    
    lea (%r14, %rsi), %r15
    movsd (%rcx, %r15, 8), %xmm3
    
    mov %r14, %r15
    sub %rsi, %r15
    movsd (%rcx, %r15, 8), %xmm4
    
    lea 1(%r14), %r15
    movsd (%rcx, %r15, 8), %xmm5
    
    mov %r14, %r15
    sub $1, %r15
    movsd (%rcx, %r15, 8), %xmm6
    
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    
    movsd %xmm0, %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    
    movsd %xmm1, (%rdx, %r14, 8)
    
    add $1, %r10
    jmp .Lk_loop2
    
.Lk_loop2_end:
    add $1, %r9
    jmp .Lj_loop2
    
.Lj_loop2_end:
    add $1, %r8
    jmp .Li_loop2
    
.Li_loop2_end:
    
    sub $1, %rdi
    jnz .Ltstep_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.Lconstant0:
    .double 0.125
.Lconstant1:
    .double 6.0
