.text
.globl heat3d
heat3d:
    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    
    # Precompute n*n
    mov %r13, %r8
    imul %r13, %r8        # r8 = n*n
    
    # Main timestep loop
    xor %r10, %r10        # r10 = t (timestep counter)
    
.Ltstep_loop:
    cmp %r10, %r12
    jge .Ldone
    
    # === Phase 1: Compute B from A ===
    
    mov $1, %r11          # r11 = i
.Li_loop1:
    mov %r13, %rax
    sub $1, %rax          # rax = n-1
    cmp %r11, %rax
    jle .Li_loop1_end
    
    mov $1, %r9           # r9 = j
.Lj_loop1:
    cmp %r9, %rax
    jle .Lj_loop1_end
    
    mov $1, %rcx          # rcx = k
.Lk_loop1:
    cmp %rcx, %rax
    jle .Lk_loop1_end
    
    # Compute index = (i*n + j)*n + k
    mov %r11, %rdx
    imul %r13, %rdx
    add %r9, %rdx
    imul %r13, %rdx
    add %rcx, %rdx        # rdx = index
    
    # Load center value from A
    movsd (%r14, %rdx, 8), %xmm0
    
    # Load i+1 neighbor
    mov %rdx, %rsi
    add %r8, %rsi
    movsd (%r14, %rsi, 8), %xmm1
    
    # Load i-1 neighbor
    mov %rdx, %rsi
    sub %r8, %rsi
    movsd (%r14, %rsi, 8), %xmm2
    
    # Load j+1 neighbor
    mov %rdx, %rsi
    add %r13, %rsi
    movsd (%r14, %rsi, 8), %xmm3
    
    # Load j-1 neighbor
    mov %rdx, %rsi
    sub %r13, %rsi
    movsd (%r14, %rsi, 8), %xmm4
    
    # Load k+1 neighbor
    mov %rdx, %rsi
    inc %rsi
    movsd (%r14, %rsi, 8), %xmm5
    
    # Load k-1 neighbor
    mov %rdx, %rsi
    dec %rsi
    movsd (%r14, %rsi, 8), %xmm6
    
    # Sum all neighbors
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1   # xmm1 = sum of all 6 neighbors
    
    # Multiply sum by 0.125
    movsd .Lconst_0125(%rip), %xmm7
    mulsd %xmm7, %xmm1   # xmm1 = 0.125 * sum
    
    # Add 0.25 * center
    movsd .Lconst_0250(%rip), %xmm7
    mulsd %xmm0, %xmm7   # xmm7 = 0.25 * center
    addsd %xmm7, %xmm1   # xmm1 = result
    
    # Store result in B
    movsd %xmm1, (%r15, %rdx, 8)
    
    inc %rcx
    jmp .Lk_loop1
.Lk_loop1_end:
    inc %r9
    jmp .Lj_loop1
.Lj_loop1_end:
    inc %r11
    jmp .Li_loop1
.Li_loop1_end:
    
    # === Phase 2: Compute A from B ===
    
    mov $1, %r11          # r11 = i
.Li_loop2:
    mov %r13, %rax
    sub $1, %rax          # rax = n-1
    cmp %r11, %rax
    jle .Li_loop2_end
    
    mov $1, %r9           # r9 = j
.Lj_loop2:
    cmp %r9, %rax
    jle .Lj_loop2_end
    
    mov $1, %rcx          # rcx = k
.Lk_loop2:
    cmp %rcx, %rax
    jle .Lk_loop2_end
    
    # Compute index
    mov %r11, %rdx
    imul %r13, %rdx
    add %r9, %rdx
    imul %r13, %rdx
    add %rcx, %rdx        # rdx = index
    
    # Load values from B
    movsd (%r15, %rdx, 8), %xmm0  # center
    
    mov %rdx, %rsi
    add %r8, %rsi
    movsd (%r15, %rsi, 8), %xmm1  # i+1
    
    mov %rdx, %rsi
    sub %r8, %rsi
    movsd (%r15, %rsi, 8), %xmm2  # i-1
    
    mov %rdx, %rsi
    add %r13, %rsi
    movsd (%r15, %rsi, 8), %xmm3  # j+1
    
    mov %rdx, %rsi
    sub %r13, %rsi
    movsd (%r15, %rsi, 8), %xmm4  # j-1
    
    mov %rdx, %rsi
    inc %rsi
    movsd (%r15, %rsi, 8), %xmm5  # k+1
    
    mov %rdx, %rsi
    dec %rsi
    movsd (%r15, %rsi, 8), %xmm6  # k-1
    
    # Sum neighbors and compute result
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1   # xmm1 = sum of neighbors
    
    movsd .Lconst_0125(%rip), %xmm7
    mulsd %xmm7, %xmm1   # xmm1 = 0.125 * sum
    
    movsd .Lconst_0250(%rip), %xmm7
    mulsd %xmm0, %xmm7   # xmm7 = 0.25 * center
    addsd %xmm7, %xmm1   # xmm1 = result
    
    # Store result in A
    movsd %xmm1, (%r14, %rdx, 8)
    
    inc %rcx
    jmp .Lk_loop2
.Lk_loop2_end:
    inc %r9
    jmp .Lj_loop2
.Lj_loop2_end:
    inc %r11
    jmp .Li_loop2
.Li_loop2_end:
    
    inc %r10
    jmp .Ltstep_loop
    
.Ldone:
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $64, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.Lconst_0125:
    .double 0.125
.Lconst_0250:
    .double 0.25
