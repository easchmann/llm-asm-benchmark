.globl heat3d
heat3d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Save callee-saved registers we'll use
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Precompute n^2
    mov r8, rsi
    imul r8, rsi       # r8 = n^2
    
    # Precompute n - 2
    lea r9, [rsi - 2]  # r9 = n - 2
    
    # Timestep loop
    xor r10, r10       # r10 = t (timestep counter)
    
.Ltimestep_loop:
    cmp r10, rdi
    jge .Ldone
    
    # First phase: compute B from A
    mov r11, 1         # r11 = i
    
.Li_loop1:
    cmp r11, r9
    jg .Li_loop1_end
    
    mov r12, 1         # r12 = j
    
.Lj_loop1:
    cmp r12, r9
    jg .Lj_loop1_end
    
    mov r13, 1         # r13 = k
    
.Lk_loop1:
    cmp r13, r9
    jg .Lk_loop1_end
    
    # Compute index = (i*n + j)*n + k
    mov r14, r11
    imul r14, rsi      # r14 = i*n
    add r14, r12       # r14 = i*n + j
    imul r14, rsi      # r14 = (i*n + j)*n
    add r14, r13       # r14 = final index
    
    # Load center value
    movsd xmm0, [rdx + r14*8]
    
    # Load neighbors (i+1, i-1, j+1, j-1, k+1, k-1)
    mov r15, r14
    add r15, r8
    movsd xmm1, [rdx + r15*8]       # A[idx + n^2]
    
    mov r15, r14
    sub r15, r8
    movsd xmm2, [rdx + r15*8]       # A[idx - n^2]
    
    mov r15, r14
    add r15, rsi
    movsd xmm3, [rdx + r15*8]       # A[idx + n]
    
    mov r15, r14
    sub r15, rsi
    movsd xmm4, [rdx + r15*8]       # A[idx - n]
    
    movsd xmm5, [rdx + r14*8 + 8]   # A[idx + 1]
    movsd xmm6, [rdx + r14*8 - 8]   # A[idx - 1]
    
    # Sum neighbors
    addsd xmm1, xmm2
    addsd xmm3, xmm4
    addsd xmm5, xmm6
    addsd xmm1, xmm3
    addsd xmm1, xmm5
    
    # Multiply neighbors by 0.125
    movsd xmm2, const_0_125(%rip)
    mulsd xmm1, xmm2
    
    # Add 0.25 * center
    movsd xmm2, const_0_25(%rip)
    mulsd xmm0, xmm2
    addsd xmm0, xmm1
    
    # Store result in B
    movsd [rcx + r14*8], xmm0
    
    inc r13
    jmp .Lk_loop1
    
.Lk_loop1_end:
    inc r12
    jmp .Lj_loop1
    
.Lj_loop1_end:
    inc r11
    jmp .Li_loop1
    
.Li_loop1_end:
    
    # Second phase: compute A from B
    mov r11, 1
    
.Li_loop2:
    cmp r11, r9
    jg .Li_loop2_end
    
    mov r12, 1
    
.Lj_loop2:
    cmp r12, r9
    jg .Lj_loop2_end
    
    mov r13, 1
    
.Lk_loop2:
    cmp r13, r9
    jg .Lk_loop2_end
    
    # Compute index
    mov r14, r11
    imul r14, rsi
    add r14, r12
    imul r14, rsi
    add r14, r13
    
    # Load center value from B
    movsd xmm0, [rcx + r14*8]
    
    # Load neighbors
    mov r15, r14
    add r15, r8
    movsd xmm1, [rcx + r15*8]
    
    mov r15, r14
    sub r15, r8
    movsd xmm2, [rcx + r15*8]
    
    mov r15, r14
    add r15, rsi
    movsd xmm3, [rcx + r15*8]
    
    mov r15, r14
    sub r15, rsi
    movsd xmm4, [rcx + r15*8]
    
    movsd xmm5, [rcx + r14*8 + 8]
    movsd xmm6, [rcx + r14*8 - 8]
    
    # Sum neighbors
    addsd xmm1, xmm2
    addsd xmm3, xmm4
    addsd xmm5, xmm6
    addsd xmm1, xmm3
    addsd xmm1, xmm5
    
    # Multiply neighbors by 0.125
    movsd xmm2, const_0_125(%rip)
    mulsd xmm1, xmm2
    
    # Add 0.25 * center
    movsd xmm2, const_0_25(%rip)
    mulsd xmm0, xmm2
    addsd xmm0, xmm1
    
    # Store result in A
    movsd [rdx + r14*8], xmm0
    
    inc r13
    jmp .Lk_loop2
    
.Lk_loop2_end:
    inc r12
    jmp .Lj_loop2
    
.Lj_loop2_end:
    inc r11
    jmp .Li_loop2
    
.Li_loop2_end:
    
    inc r10
    jmp .Ltimestep_loop
    
.Ldone:
    # Restore callee-saved registers
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.section .rodata
const_0_125:
    .double 0.125
const_0_25:
    .double 0.25
