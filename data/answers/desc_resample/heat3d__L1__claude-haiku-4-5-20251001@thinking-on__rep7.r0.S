.text
.globl heat3d
.align 16
heat3d:
    push rbp
    mov rbp, rsp
    sub rsp, 8
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    mov r12, rsi      # r12 = n
    mov r13, rdi      # r13 = tsteps
    mov rbx, rdx      # rbx = A
    mov [rbp-8], rcx  # save B on stack
    
    # Compute n*n for stride calculations
    mov r8, r12
    imul r8, r12      # r8 = n*n
    
    xor r11, r11      # r11 = time step counter
    
.tstep_loop:
    cmp r11, r13
    jge .end_tsteps
    
    # Pass 1: A -> B
    mov r14, rbx           # r14 = A (source)
    mov r15, [rbp-8]       # r15 = B (dest)
    
    mov r10, 1             # r10 = i
.p1_i:
    lea rax, [r12-1]       # rax = n-1
    cmp r10, rax
    jge .p1_done
    
    mov r9, 1              # r9 = j
.p1_j:
    cmp r9, rax
    jge .p1_next_i
    
    mov rcx, 1             # rcx = k
.p1_k:
    cmp rcx, rax
    jge .p1_next_j
    
    # Compute linear index: (i*n + j)*n + k
    mov rdx, r10
    imul rdx, r12
    add rdx, r9
    imul rdx, r12
    add rdx, rcx
    
    # Load center value
    movsd xmm0, [r14 + rdx*8]
    
    # Load 6 neighbors
    mov rsi, rdx
    add rsi, r8
    movsd xmm1, [r14 + rsi*8]  # i+1
    
    mov rsi, rdx
    sub rsi, r8
    movsd xmm2, [r14 + rsi*8]  # i-1
    
    mov rsi, rdx
    add rsi, r12
    movsd xmm3, [r14 + rsi*8]  # j+1
    
    mov rsi, rdx
    sub rsi, r12
    movsd xmm4, [r14 + rsi*8]  # j-1
    
    mov rsi, rdx
    add rsi, 1
    movsd xmm5, [r14 + rsi*8]  # k+1
    
    mov rsi, rdx
    sub rsi, 1
    movsd xmm6, [r14 + rsi*8]  # k-1
    
    # Sum neighbors
    addsd xmm1, xmm2
    addsd xmm3, xmm4
    addsd xmm5, xmm6
    addsd xmm1, xmm3
    addsd xmm1, xmm5
    
    # Compute: 0.25*center + 0.125*neighbor_sum
    mulsd xmm0, [rel .const_0_25]
    mulsd xmm1, [rel .const_0_125]
    addsd xmm0, xmm1
    
    # Store result in B
    movsd [r15 + rdx*8], xmm0
    
    inc rcx
    jmp .p1_k
    
.p1_next_j:
    inc r9
    jmp .p1_j
    
.p1_next_i:
    inc r10
    jmp .p1_i
    
.p1_done:
    # Pass 2: B -> A
    mov r14, [rbp-8]       # r14 = B (source)
    mov r15, rbx           # r15 = A (dest)
    
    mov r10, 1             # r10 = i
.p2_i:
    cmp r10, rax
    jge .p2_done
    
    mov r9, 1              # r9 = j
.p2_j:
    cmp r9, rax
    jge .p2_next_i
    
    mov rcx, 1             # rcx = k
.p2_k:
    cmp rcx, rax
    jge .p2_next_j
    
    # Compute linear index
    mov rdx, r10
    imul rdx, r12
    add rdx, r9
    imul rdx, r12
    add rdx, rcx
    
    # Load center value
    movsd xmm0, [r14 + rdx*8]
    
    # Load 6 neighbors
    mov rsi, rdx
    add rsi, r8
    movsd xmm1, [r14 + rsi*8]
    
    mov rsi, rdx
    sub rsi, r8
    movsd xmm2, [r14 + rsi*8]
    
    mov rsi, rdx
    add rsi, r12
    movsd xmm3, [r14 + rsi*8]
    
    mov rsi, rdx
    sub rsi, r12
    movsd xmm4, [r14 + rsi*8]
    
    mov rsi, rdx
    add rsi, 1
    movsd xmm5, [r14 + rsi*8]
    
    mov rsi, rdx
    sub rsi, 1
    movsd xmm6, [r14 + rsi*8]
    
    # Sum neighbors
    addsd xmm1, xmm2
    addsd xmm3, xmm4
    addsd xmm5, xmm6
    addsd xmm1, xmm3
    addsd xmm1, xmm5
    
    # Compute result
    mulsd xmm0, [rel .const_0_25]
    mulsd xmm1, [rel .const_0_125]
    addsd xmm0, xmm1
    
    # Store result in A
    movsd [r15 + rdx*8], xmm0
    
    inc rcx
    jmp .p2_k
    
.p2_next_j:
    inc r9
    jmp .p2_j
    
.p2_next_i:
    inc r10
    jmp .p2_i
    
.p2_done:
    inc r11
    jmp .tstep_loop
    
.end_tsteps:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    
    leave
    ret

.section .rodata
.align 16
.const_0_125:
    .double 0.125
.const_0_25:
    .double 0.25
