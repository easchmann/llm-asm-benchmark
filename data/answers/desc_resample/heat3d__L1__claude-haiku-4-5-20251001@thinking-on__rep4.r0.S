.globl heat3d
heat3d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    test %rdi, %rdi
    jle .Ldone
    
    # r8 = tsteps
    mov %rdi, %r8
    
    # r9 = n
    mov %rsi, %r9
    
    # r10 = A
    mov %rdx, %r10
    
    # r11 = B
    mov %rcx, %r11
    
.Ltimestep_loop:
    # Phase 1: B <- f(A)
    mov $1, %r13        # i = 1
    
.Li1:
    lea -1(%r9), %rbx   # rbx = n-1
    cmp %rbx, %r13
    jge .Lphase2
    
    mov $1, %r14        # j = 1
    
.Lj1:
    cmp %rbx, %r14
    jge .Lnext_i1
    
    mov $1, %r15        # k = 1
    
.Lk1:
    cmp %rbx, %r15
    jge .Lnext_j1
    
    # Compute linear index for (i,j,k)
    mov %r13, %rax
    imul %r9, %rax
    add %r14, %rax
    imul %r9, %rax
    add %r15, %rax
    
    # Load center
    movsd 0(%r10, %rax, 8), %xmm0
    
    # Load (i+1,j,k)
    mov %r13, %r12
    inc %r12
    imul %r9, %r12
    add %r14, %r12
    imul %r9, %r12
    add %r15, %r12
    movsd 0(%r10, %r12, 8), %xmm1
    
    # Load (i-1,j,k)
    mov %r13, %r12
    dec %r12
    imul %r9, %r12
    add %r14, %r12
    imul %r9, %r12
    add %r15, %r12
    movsd 0(%r10, %r12, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load (i,j+1,k)
    mov %r13, %r12
    imul %r9, %r12
    add %r14, %r12
    inc %r12
    imul %r9, %r12
    add %r15, %r12
    movsd 0(%r10, %r12, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load (i,j-1,k)
    mov %r13, %r12
    imul %r9, %r12
    add %r14, %r12
    dec %r12
    imul %r9, %r12
    add %r15, %r12
    movsd 0(%r10, %r12, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load (i,j,k+1)
    mov %r13, %r12
    imul %r9, %r12
    add %r14, %r12
    imul %r9, %r12
    add %r15, %r12
    inc %r12
    movsd 0(%r10, %r12, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load (i,j,k-1)
    mov %r13, %r12
    imul %r9, %r12
    add %r14, %r12
    imul %r9, %r12
    add %r15, %r12
    dec %r12
    movsd 0(%r10, %r12, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Compute result: center * 0.25 + neighbors * 0.125
    movsd .LC0(%rip), %xmm3  # 0.25
    mulsd %xmm3, %xmm0
    movsd .LC1(%rip), %xmm3  # 0.125
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    
    # Store to B[i,j,k]
    movsd %xmm0, 0(%r11, %rax, 8)
    
    inc %r15
    jmp .Lk1
    
.Lnext_j1:
    inc %r14
    jmp .Lj1
    
.Lnext_i1:
    inc %r13
    jmp .Li1
    
.Lphase2:
    # Phase 2: A <- f(B)
    mov $1, %r13
    
.Li2:
    lea -1(%r9), %rbx
    cmp %rbx, %r13
    jge .Ltimestep_end
    
    mov $1, %r14
    
.Lj2:
    cmp %rbx, %r14
    jge .Lnext_i2
    
    mov $1, %r15
    
.Lk2:
    cmp %rbx, %r15
    jge .Lnext_j2
    
    # Compute linear index for (i,j,k)
    mov %r13, %rax
    imul %r9, %rax
    add %r14, %rax
    imul %r9, %rax
    add %r15, %rax
    
    # Load center
    movsd 0(%r11, %rax, 8), %xmm0
    
    # Load (i+1,j,k)
    mov %r13, %r12
    inc %r12
    imul %r9, %r12
    add %r14, %r12
    imul %r9, %r12
    add %r15, %r12
    movsd 0(%r11, %r12, 8), %xmm1
    
    # Load (i-1,j,k)
    mov %r13, %r12
    dec %r12
    imul %r9, %r12
    add %r14, %r12
    imul %r9, %r12
    add %r15, %r12
    movsd 0(%r11, %r12, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load (i,j+1,k)
    mov %r13, %r12
    imul %r9, %r12
    add %r14, %r12
    inc %r12
    imul %r9, %r12
    add %r15, %r12
    movsd 0(%r11, %r12, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load (i,j-1,k)
    mov %r13, %r12
    imul %r9, %r12
    add %r14, %r12
    dec %r12
    imul %r9, %r12
    add %r15, %r12
    movsd 0(%r11, %r12, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load (i,j,k+1)
    mov %r13, %r12
    imul %r9, %r12
    add %r14, %r12
    imul %r9, %r12
    add %r15, %r12
    inc %r12
    movsd 0(%r11, %r12, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load (i,j,k-1)
    mov %r13, %r12
    imul %r9, %r12
    add %r14, %r12
    imul %r9, %r12
    add %r15, %r12
    dec %r12
    movsd 0(%r11, %r12, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Compute result
    movsd .LC0(%rip), %xmm3
    mulsd %xmm3, %xmm0
    movsd .LC1(%rip), %xmm3
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    
    # Store to A[i,j,k]
    movsd %xmm0, 0(%r10, %rax, 8)
    
    inc %r15
    jmp .Lk2
    
.Lnext_j2:
    inc %r14
    jmp .Lj2
    
.Lnext_i2:
    inc %r13
    jmp .Li2
    
.Ltimestep_end:
    dec %r8
    jnz .Ltimestep_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.LC0:
    .double 0.25
.LC1:
    .double 0.125
