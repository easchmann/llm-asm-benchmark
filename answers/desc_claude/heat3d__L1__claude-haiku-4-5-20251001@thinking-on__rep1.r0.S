.globl heat3d
heat3d:
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12, rdi            # r12 = tsteps
    mov r13, rsi            # r13 = n
    mov r14, rdx            # r14 = A
    mov r15, rcx            # r15 = B
    
    # Pre-compute n^2 for index calculations
    mov rax, r13
    imul rax, r13           # rax = n*n
    mov r8, rax             # r8 = n^2
    
    xor r11, r11            # r11 = timestep counter
    
.tstep_loop:
    cmp r11, r12
    jge .exit
    
    # Phase 1: B[i,j,k] = f(A[i,j,k])
    mov rax, 1              # i = 1
.p1_i:
    mov rbx, r13
    dec rbx                 # rbx = n-1
    cmp rax, rbx
    jge .p1_done
    
    mov rbx, 1              # j = 1
.p1_j:
    mov rcx, r13
    dec rcx
    cmp rbx, rcx
    jge .p1_i_inc
    
    mov rcx, 1              # k = 1
.p1_k:
    mov rdx, r13
    dec rdx
    cmp rcx, rdx
    jge .p1_j_inc
    
    # Calculate index: (i*n + j)*n + k
    mov r9, rax
    imul r9, r13            # r9 = i*n
    add r9, rbx             # r9 = i*n + j
    imul r9, r13            # r9 = (i*n + j)*n
    add r9, rcx             # r9 = (i*n + j)*n + k
    
    # Load A[i,j,k]
    movsd xmm0, [r14 + r9*8]
    
    # i dimension: A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    mov r10, r9
    add r10, r8             # Index for i+1
    movsd xmm1, [r14 + r10*8]
    
    mov r10, r9
    sub r10, r8             # Index for i-1
    movsd xmm2, [r14 + r10*8]
    
    addsd xmm1, xmm2        # xmm1 = A[i+1] + A[i-1]
    movsd xmm3, xmm0
    addsd xmm3, xmm3        # xmm3 = 2*A[i,j,k]
    subsd xmm1, xmm3        # xmm1 = i contribution
    
    # j dimension: A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    mov r10, r9
    add r10, r13            # Index for j+1
    movsd xmm2, [r14 + r10*8]
    
    mov r10, r9
    sub r10, r13            # Index for j-1
    movsd xmm3, [r14 + r10*8]
    
    addsd xmm2, xmm3        # xmm2 = A[j+1] + A[j-1]
    movsd xmm3, xmm0
    addsd xmm3, xmm3
    subsd xmm2, xmm3        # xmm2 = j contribution
    
    # k dimension: A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    mov r10, r9
    add r10, 1              # Index for k+1
    movsd xmm3, [r14 + r10*8]
    
    mov r10, r9
    sub r10, 1              # Index for k-1
    movsd xmm4, [r14 + r10*8]
    
    addsd xmm3, xmm4        # xmm3 = A[k+1] + A[k-1]
    movsd xmm4, xmm0
    addsd xmm4, xmm4
    subsd xmm3, xmm4        # xmm3 = k contribution
    
    # Sum all stencil contributions
    addsd xmm1, xmm2
    addsd xmm1, xmm3
    
    # Multiply by 0.125
    movsd xmm2, [rel heat3d_factor]
    mulsd xmm1, xmm2
    
    # B[i,j,k] = A[i,j,k] + 0.125 * stencil
    addsd xmm0, xmm1
    movsd [r15 + r9*8], xmm0
    
    inc rcx
    jmp .p1_k
    
.p1_j_inc:
    inc rbx
    jmp .p1_j
    
.p1_i_inc:
    inc rax
    jmp .p1_i
    
.p1_done:
    # Phase 2: A[i,j,k] = f(B[i,j,k])
    mov rax, 1              # i = 1
.p2_i:
    mov rbx, r13
    dec rbx
    cmp rax, rbx
    jge .next_tstep
    
    mov rbx, 1              # j = 1
.p2_j:
    mov rcx, r13
    dec rcx
    cmp rbx, rcx
    jge .p2_i_inc
    
    mov rcx, 1              # k = 1
.p2_k:
    mov rdx, r13
    dec rdx
    cmp rcx, rdx
    jge .p2_j_inc
    
    # Calculate index
    mov r9, rax
    imul r9, r13
    add r9, rbx
    imul r9, r13
    add r9, rcx
    
    # Load B[i,j,k]
    movsd xmm0, [r15 + r9*8]
    
    # i dimension (using B)
    mov r10, r9
    add r10, r8
    movsd xmm1, [r15 + r10*8]
    
    mov r10, r9
    sub r10, r8
    movsd xmm2, [r15 + r10*8]
    
    addsd xmm1, xmm2
    movsd xmm3, xmm0
    addsd xmm3, xmm3
    subsd xmm1, xmm3
    
    # j dimension
    mov r10, r9
    add r10, r13
    movsd xmm2, [r15 + r10*8]
    
    mov r10, r9
    sub r10, r13
    movsd xmm3, [r15 + r10*8]
    
    addsd xmm2, xmm3
    movsd xmm3, xmm0
    addsd xmm3, xmm3
    subsd xmm2, xmm3
    
    # k dimension
    mov r10, r9
    add r10, 1
    movsd xmm3, [r15 + r10*8]
    
    mov r10, r9
    sub r10, 1
    movsd xmm4, [r15 + r10*8]
    
    addsd xmm3, xmm4
    movsd xmm4, xmm0
    addsd xmm4, xmm4
    subsd xmm3, xmm4
    
    # Sum all
    addsd xmm1, xmm2
    addsd xmm1, xmm3
    
    # Multiply by 0.125
    movsd xmm2, [rel heat3d_factor]
    mulsd xmm1, xmm2
    
    # A[i,j,k] = B[i,j,k] + 0.125 * stencil
    addsd xmm0, xmm1
    movsd [r14 + r9*8], xmm0
    
    inc rcx
    jmp .p2_k
    
.p2_j_inc:
    inc rbx
    jmp .p2_j
    
.p2_i_inc:
    inc rax
    jmp .p2_i
    
.next_tstep:
    inc r11
    jmp .tstep_loop
    
.exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.section .rodata
heat3d_factor: .double 0.125
