.globl jacobi2d

jacobi2d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to double array)
    # rcx = B (pointer to double array)
    
    # Check if tsteps <= 0
    test rdi, rdi
    jle .done
    
    # Check if n < 3
    cmp rsi, 3
    jl .done
    
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 8      # Align stack to 16 bytes
    
    mov r12, rdi    # r12 = tsteps
    mov r13, rsi    # r13 = n
    mov r14, rdx    # r14 = A
    mov rbx, rcx    # rbx = B
    
    # Coefficient 0.2
    movsd xmm15, [rip + coeff_0_2]
    
.timestep_loop:
    # B = f(A, B) for interior elements
    mov r8, 1       # i = 1
.loop_b_i:
    cmp r8, r13
    jge .loop_b_done
    dec r8          # i from 1 to n-2
    cmp r8, 1
    jl .loop_b_i_next
    cmp r8, r13
    jge .loop_b_done
    
    mov r9, 1       # j = 1
.loop_b_j:
    cmp r9, r13
    jge .loop_b_j_done
    dec r9          # j from 1 to n-2
    cmp r9, 1
    jl .loop_b_j_next
    cmp r9, r13
    jge .loop_b_j_done
    
    # Compute index in A: i*n + j
    mov rax, r8
    imul rax, r13
    add rax, r9
    
    # Get neighbors from A
    movsd xmm0, [r14 + rax*8]       # A[i,j]
    
    movsd xmm1, [r14 + rax*8 - 8]   # A[i,j-1] (left)
    addsd xmm0, xmm1
    
    movsd xmm1, [r14 + rax*8 + 8]   # A[i,j+1] (right)
    addsd xmm0, xmm1
    
    mov rax, r8
    sub rax, 1
    imul rax, r13
    add rax, r9
    movsd xmm1, [r14 + rax*8]       # A[i-1,j] (up)
    addsd xmm0, xmm1
    
    mov rax, r8
    add rax, 1
    imul rax, r13
    add rax, r9
    movsd xmm1, [r14 + rax*8]       # A[i+1,j] (down)
    addsd xmm0, xmm1
    
    # Multiply by 0.2
    mulsd xmm0, xmm15
    
    # Store in B[i,j]
    mov rax, r8
    imul rax, r13
    add rax, r9
    movsd [rbx + rax*8], xmm0
    
.loop_b_j_next:
    inc r9
    jmp .loop_b_j
    
.loop_b_j_done:
    inc r8
    jmp .loop_b_i
    
.loop_b_i_next:
    inc r8
    jmp .loop_b_i
    
.loop_b_done:
    # A = f(B, A) for interior elements
    mov r8, 1       # i = 1
.loop_a_i:
    cmp r8, r13
    jge .loop_a_done
    
    mov r9, 1       # j = 1
.loop_a_j:
    cmp r9, r13
    jge .loop_a_j_done
    
    # Compute index in B: i*n + j
    mov rax, r8
    imul rax, r13
    add rax, r9
    
    # Get neighbors from B
    movsd xmm0, [rbx + rax*8]       # B[i,j]
    
    movsd xmm1, [rbx + rax*8 - 8]   # B[i,j-1] (left)
    addsd xmm0, xmm1
    
    movsd xmm1, [rbx + rax*8 + 8]   # B[i,j+1] (right)
    addsd xmm0, xmm1
    
    mov rax, r8
    sub rax, 1
    imul rax, r13
    add rax, r9
    movsd xmm1, [rbx + rax*8]       # B[i-1,j] (up)
    addsd xmm0, xmm1
    
    mov rax, r8
    add rax, 1
    imul rax, r13
    add rax, r9
    movsd xmm1, [rbx + rax*8]       # B[i+1,j] (down)
    addsd xmm0, xmm1
    
    # Multiply by 0.2
    mulsd xmm0, xmm15
    
    # Store in A[i,j]
    mov rax, r8
    imul rax, r13
    add rax, r9
    movsd [r14 + rax*8], xmm0
    
.loop_a_j_next:
    inc r9
    jmp .loop_a_j
    
.loop_a_j_done:
    inc r8
    jmp .loop_a_i
    
.loop_a_done:
    dec r12
    jnz .timestep_loop
    
    add rsp, 8
    pop r14
    pop r13
    pop r12
    pop rbx
    
.done:
    ret

.section .rodata
coeff_0_2:
    .double 0.2
