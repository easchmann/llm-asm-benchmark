.globl heat3d

heat3d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    push rbp
    mov rbp, rsp
    sub rsp, 32
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12, rdi        # r12 = tsteps
    mov r13, rsi        # r13 = n
    mov r14, rdx        # r14 = A
    mov r15, rcx        # r15 = B
    
    # Calculate n squared
    mov rax, r13
    imul rax, r13
    mov rbx, rax        # rbx = n*n
    
    # Loop over timesteps
    xor r8, r8          # r8 = timestep counter
    
.tstep_loop:
    cmp r8, r12
    jge .done
    
    # Determine source and destination
    mov rax, r8
    and rax, 1
    mov r9, r14         # src initially = A
    mov r10, r15        # dst initially = B
    test rax, rax
    jz .src_ready
    
    # Swap for odd timesteps
    mov r9, r15
    mov r10, r14
    
.src_ready:
    # i loop: 1 to n-2
    mov r11, 1
    
.i_loop:
    mov rax, r13
    sub rax, 1
    cmp r11, rax
    jge .tstep_done
    
    mov rcx, 1          # j
    
.j_loop:
    mov rax, r13
    sub rax, 1
    cmp rcx, rax
    jge .i_done
    
    mov rdx, 1          # k
    
.k_loop:
    mov rax, r13
    sub rax, 1
    cmp rdx, rax
    jge .j_done
    
    # Calculate offset: (i*n + j)*n + k
    mov rax, r11
    imul rax, r13
    add rax, rcx
    imul rax, r13
    add rax, rdx
    
    # Load center and neighbors
    movsd xmm0, [r9 + rax*8]    # center
    
    # i+1 neighbor offset: offset + n*n
    mov rbx, r13
    imul rbx, r13
    movsd xmm1, [r9 + rax*8 + rbx*8]
    
    # i-1 neighbor
    movsd xmm2, [r9 + rax*8 - rbx*8]
    
    # j+1 neighbor offset: offset + n
    movsd xmm3, [r9 + rax*8 + r13*8]
    
    # j-1 neighbor
    movsd xmm4, [r9 + rax*8 - r13*8]
    
    # k+1 neighbor
    movsd xmm5, [r9 + rax*8 + 8]
    
    # k-1 neighbor
    movsd xmm6, [r9 + rax*8 - 8]
    
    # Compute: center + 0.125*((i+1)+(i-1)-2*center) + 0.125*((j+1)+(j-1)-2*center) + 0.125*((k+1)+(k-1)-2*center)
    movsd xmm7, [rip + .const]  # 0.125
    
    # i-direction: (xmm1 + xmm2 - 2*xmm0)
    movsd xmm8, xmm0
    addsd xmm8, xmm0
    movsd xmm9, xmm1
    addsd xmm9, xmm2
    subsd xmm9, xmm8
    mulsd xmm9, xmm7
    addsd xmm0, xmm9
    
    # j-direction: (xmm3 + xmm4 - 2*center)
    movsd xmm8, xmm0
    subsd xmm8, xmm9
    addsd xmm8, xmm8  # now xmm8 = 2*center
    movsd xmm9, xmm3
    addsd xmm9, xmm4
    subsd xmm9, xmm8
    mulsd xmm9, xmm7
    addsd xmm0, xmm9
    
    # k-direction: (xmm5 + xmm6 - 2*center)
    movsd xmm1, [r9 + rax*8]    # reload original center
    movsd xmm8, xmm1
    addsd xmm8, xmm1
    movsd xmm9, xmm5
    addsd xmm9, xmm6
    subsd xmm9, xmm8
    mulsd xmm9, xmm7
    addsd xmm0, xmm9
    
    # Store result
    movsd [r10 + rax*8], xmm0
    
    add rdx, 1
    jmp .k_loop
    
.j_done:
    add rcx, 1
    jmp .j_loop
    
.i_done:
    add r11, 1
    jmp .i_loop
    
.tstep_done:
    add r8, 1
    jmp .tstep_loop
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    add rsp, 32
    pop rbp
    ret

.section .rodata
.align 8
.const:
    .double 0.125
