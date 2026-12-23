.globl heat3d
.type heat3d, @function

heat3d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0
    test rdi, rdi
    jle .return
    
    # Check if n <= 2
    cmp rsi, 3
    jl .return
    
    # Save callee-saved registers
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 0x20
    
    # r12 = tsteps, r13 = n, r14 = A, r15 = B (will use r15 later)
    mov r12, rdi        # tsteps
    mov r13, rsi        # n
    mov r14, rdx        # A
    # rcx already has B
    
    # Precompute n*n for indexing
    mov rax, r13
    imul rax, r13
    mov rbx, rax        # rbx = n*n
    
    xor r11, r11        # t = 0
    
.time_loop:
    cmp r11, r12
    jge .time_done
    
    # First phase: compute B from A
    mov r10, 1          # i = 1
.phase1_i_loop:
    cmp r10, r13
    jge .phase1_i_done
    sub r10, 1
    cmp r10, 0
    jle .phase1_i_loop_end
    add r10, 1
    
    mov r9, 1           # j = 1
.phase1_j_loop:
    cmp r9, r13
    jge .phase1_j_done
    sub r9, 1
    cmp r9, 0
    jle .phase1_j_loop_end
    add r9, 1
    
    mov r8, 1           # k = 1
.phase1_k_loop:
    cmp r8, r13
    jge .phase1_k_done
    sub r8, 1
    cmp r8, 0
    jle .phase1_k_loop_end
    add r8, 1
    
    # Calculate index for (i, j, k) in A
    # index = (i*n + j)*n + k
    mov rax, r10
    imul rax, r13
    add rax, r9
    imul rax, r13
    add rax, r8
    
    # Load A[i,j,k]
    movsd xmm0, [r14 + rax*8]
    
    # Calculate A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    mov rsi, r10
    add rsi, 1
    imul rsi, r13
    add rsi, r9
    imul rsi, r13
    add rsi, r8
    movsd xmm1, [r14 + rsi*8]
    
    mov rsi, r10
    sub rsi, 1
    imul rsi, r13
    add rsi, r9
    imul rsi, r13
    add rsi, r8
    movsd xmm2, [r14 + rsi*8]
    
    subsd xmm1, xmm0
    subsd xmm1, xmm0
    addsd xmm1, xmm2
    mulsd xmm1, [rel const_0_125]
    
    # Calculate A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    mov rsi, r10
    imul rsi, r13
    mov rax, r9
    add rax, 1
    add rsi, rax
    imul rsi, r13
    add rsi, r8
    movsd xmm3, [r14 + rsi*8]
    
    mov rsi, r10
    imul rsi, r13
    mov rax, r9
    sub rax, 1
    add rsi, rax
    imul rsi, r13
    add rsi, r8
    movsd xmm4, [r14 + rsi*8]
    
    subsd xmm3, xmm0
    subsd xmm3, xmm0
    addsd xmm3, xmm4
    mulsd xmm3, [rel const_0_125]
    
    # Calculate A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    mov rsi, r10
    imul rsi, r13
    add rsi, r9
    imul rsi, r13
    mov rax, r8
    add rax, 1
    add rsi, rax
    movsd xmm5, [r14 + rsi*8]
    
    mov rsi, r10
    imul rsi, r13
    add rsi, r9
    imul rsi, r13
    mov rax, r8
    sub rax, 1
    add rsi, rax
    movsd xmm6, [r14 + rsi*8]
    
    subsd xmm5, xmm0
    subsd xmm5, xmm0
    addsd xmm5, xmm6
    mulsd xmm5, [rel const_0_125]
    
    # B[i,j,k] = term1 + term2 + term3 + A[i,j,k]
    addsd xmm1, xmm3
    addsd xmm1, xmm5
    addsd xmm1, xmm0
    
    # Store in B
    mov rsi, r10
    imul rsi, r13
    add rsi, r9
    imul rsi, r13
    add rsi, r8
    movsd [rcx + rsi*8], xmm1
    
    add r8, 1
    cmp r8, r13
    jl .phase1_k_loop
    
.phase1_k_loop_end:
.phase1_k_done:
    add r9, 1
    cmp r9, r13
    jl .phase1_j_loop
    
.phase1_j_loop_end:
.phase1_j_done:
    add r10, 1
    cmp r10, r13
    jl .phase1_i_loop
    
.phase1_i_loop_end:
.phase1_i_done:
    
    # Second phase: compute A from B (same structure, swapping A and B)
    mov r10, 1          # i = 1
.phase2_i_loop:
    cmp r10, r13
    jge .phase2_i_done
    sub r10, 1
    cmp r10, 0
    jle .phase2_i_loop_end
    add r10, 1
    
    mov r9, 1           # j = 1
.phase2_j_loop:
    cmp r9, r13
    jge .phase2_j_done
    sub r9, 1
    cmp r9, 0
    jle .phase2_j_loop_end
    add r9, 1
    
    mov r8, 1           # k = 1
.phase2_k_loop:
    cmp r8, r13
    jge .phase2_k_done
    sub r8, 1
    cmp r8, 0
    jle .phase2_k_loop_end
    add r8, 1
    
    # Calculate index for (i, j, k) in B
    mov rax, r10
    imul rax, r13
    add rax, r9
    imul rax, r13
    add rax, r8
    
    # Load B[i,j,k]
    movsd xmm0, [rcx + rax*8]
    
    # Calculate B[i+1,j,k] - 2*B[i,j,k] + B[i-1,j,k]
    mov rsi, r10
    add rsi, 1
    imul rsi, r13
    add rsi, r9
    imul rsi, r13
    add rsi, r8
    movsd xmm1, [rcx + rsi*8]
    
    mov rsi, r10
    sub rsi, 1
    imul rsi, r13
    add rsi, r9
    imul rsi, r13
    add rsi, r8
    movsd xmm2, [rcx + rsi*8]
    
    subsd xmm1, xmm0
    subsd xmm1, xmm0
    addsd xmm1, xmm2
    mulsd xmm1, [rel const_0_125]
    
    # Calculate B[i,j+1,k] - 2*B[i,j,k] + B[i,j-1,k]
    mov rsi, r10
    imul rsi, r13
    mov rax, r9
    add rax, 1
    add rsi, rax
    imul rsi, r13
    add rsi, r8
    movsd xmm3, [rcx + rsi*8]
    
    mov rsi, r10
    imul rsi, r13
    mov rax, r9
    sub rax, 1
    add rsi, rax
    imul rsi, r13
    add rsi, r8
    movsd xmm4, [rcx + rsi*8]
    
    subsd xmm3, xmm0
    subsd xmm3, xmm0
    addsd xmm3, xmm4
    mulsd xmm3, [rel const_0_125]
    
    # Calculate B[i,j,k+1] - 2*B[i,j,k] + B[i,j,k-1]
    mov rsi, r10
    imul rsi, r13
    add rsi, r9
    imul rsi, r13
    mov rax, r8
    add rax, 1
    add rsi, rax
    movsd xmm5, [rcx + rsi*8]
    
    mov rsi, r10
    imul rsi, r13
    add rsi, r9
    imul rsi, r13
    mov rax, r8
    sub rax, 1
    add rsi, rax
    movsd xmm6, [rcx + rsi*8]
    
    subsd xmm5, xmm0
    subsd xmm5, xmm0
    addsd xmm5, xmm6
    mulsd xmm5, [rel const_0_125]
    
    # A[i,j,k] = term1 + term2 + term3 + B[i,j,k]
    addsd xmm1, xmm3
    addsd xmm1, xmm5
    addsd xmm1, xmm0
    
    # Store in A
    mov rsi, r10
    imul rsi, r13
    add rsi, r9
    imul rsi, r13
    add rsi, r8
    movsd [r14 + rsi*8], xmm1
    
    add r8, 1
    cmp r8, r13
    jl .phase2_k_loop
    
.phase2_k_loop_end:
.phase2_k_done:
    add r9, 1
    cmp r9, r13
    jl .phase2_j_loop
    
.phase2_j_loop_end:
.phase2_j_done:
    add r10, 1
    cmp r10, r13
    jl .phase2_i_loop
    
.phase2_i_loop_end:
.phase2_i_done:
    
    add r11, 1
    cmp r11, r12
    jl .time_loop
    
.time_done:
    add rsp, 0x20
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    
.return:
    ret

.section .rodata
.align 8
const_0_125:
    .double 0.125
