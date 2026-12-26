.globl heat3d

heat3d:
    push rbp
    mov rbp, rsp
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    mov r12, rdi        # r12 = tsteps
    mov r13, rsi        # r13 = n
    mov r14, rdx        # r14 = *A
    mov r15, rcx        # r15 = *B
    
    test r12, r12
    jz .exit
    
    lea rax, [r13 - 1]  # rax = n - 1 (loop limit)
    
    # Pre-load the constant 0.125 into xmm5
    movsd xmm5, [rel .oneEighth]
    
    .align 16
.tstep_loop:
    # First half: B = A + 0.125 * laplacian(A)
    
    mov r8, 1           # i = 1
.loop1_i:
    cmp r8, rax
    jge .loop1_i_end
    
    mov r9, 1           # j = 1
.loop1_j:
    cmp r9, rax
    jge .loop1_j_end
    
    # Base index = (i*n + j)*n
    mov rbx, r8
    imul rbx, r13
    add rbx, r9
    imul rbx, r13
    
    mov r10, 1          # k = 1
.loop1_k:
    cmp r10, rax
    jge .loop1_k_end
    
    lea rcx, [rbx + r10]  # index = (i*n + j)*n + k
    
    # Load A[i,j,k]
    movsd xmm0, [r14 + rcx*8]
    
    # Compute D_i A = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    mov r11, r13
    imul r11, r13       # r11 = n*n
    
    movsd xmm1, [r14 + rcx*8 + r11*8]  # A[i+1,j,k]
    movsd xmm2, [r14 + rcx*8 - r11*8]  # A[i-1,j,k]
    
    addsd xmm1, xmm2
    movsd xmm2, xmm0
    addsd xmm2, xmm2
    subsd xmm1, xmm2
    # xmm1 = D_i A
    
    # Compute D_j A = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    movsd xmm0, [r14 + rcx*8]
    
    movsd xmm2, [r14 + rcx*8 + r13*8]  # A[i,j+1,k]
    movsd xmm3, [r14 + rcx*8 - r13*8]  # A[i,j-1,k]
    
    addsd xmm2, xmm3
    movsd xmm3, xmm0
    addsd xmm3, xmm3
    subsd xmm2, xmm3
    # xmm2 = D_j A
    
    # Compute D_k A = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    movsd xmm0, [r14 + rcx*8]
    
    movsd xmm3, [r14 + rcx*8 + 8]   # A[i,j,k+1]
    movsd xmm4, [r14 + rcx*8 - 8]   # A[i,j,k-1]
    
    addsd xmm3, xmm4
    movsd xmm4, xmm0
    addsd xmm4, xmm4
    subsd xmm3, xmm4
    # xmm3 = D_k A
    
    # Sum: D_i + D_j + D_k
    addsd xmm1, xmm2
    addsd xmm1, xmm3
    
    # Multiply by 0.125
    mulsd xmm1, xmm5
    
    # Load A[i,j,k] and add
    movsd xmm0, [r14 + rcx*8]
    addsd xmm0, xmm1
    
    # Store B[i,j,k]
    movsd [r15 + rcx*8], xmm0
    
    inc r10
    jmp .loop1_k
    
.loop1_k_end:
    inc r9
    jmp .loop1_j
    
.loop1_j_end:
    inc r8
    jmp .loop1_i
    
.loop1_i_end:
    
    # Second half: A = B + 0.125 * laplacian(B)
    
    mov r8, 1           # i = 1
.loop2_i:
    cmp r8, rax
    jge .loop2_i_end
    
    mov r9, 1           # j = 1
.loop2_j:
    cmp r9, rax
    jge .loop2_j_end
    
    mov rbx, r8
    imul rbx, r13
    add rbx, r9
    imul rbx, r13
    
    mov r10, 1          # k = 1
.loop2_k:
    cmp r10, rax
    jge .loop2_k_end
    
    lea rcx, [rbx + r10]
    
    # Load B[i,j,k]
    movsd xmm0, [r15 + rcx*8]
    
    # Compute D_i B
    mov r11, r13
    imul r11, r13
    
    movsd xmm1, [r15 + rcx*8 + r11*8]
    movsd xmm2, [r15 + rcx*8 - r11*8]
    
    addsd xmm1, xmm2
    movsd xmm2, xmm0
    addsd xmm2, xmm2
    subsd xmm1, xmm2
    
    # Compute D_j B
    movsd xmm0, [r15 + rcx*8]
    
    movsd xmm2, [r15 + rcx*8 + r13*8]
    movsd xmm3, [r15 + rcx*8 - r13*8]
    
    addsd xmm2, xmm3
    movsd xmm3, xmm0
    addsd xmm3, xmm3
    subsd xmm2, xmm3
    
    # Compute D_k B
    movsd xmm0, [r15 + rcx*8]
    
    movsd xmm3, [r15 + rcx*8 + 8]
    movsd xmm4, [r15 + rcx*8 - 8]
    
    addsd xmm3, xmm4
    movsd xmm4, xmm0
    addsd xmm4, xmm4
    subsd xmm3, xmm4
    
    # Sum
    addsd xmm1, xmm2
    addsd xmm1, xmm3
    
    # Multiply by 0.125
    mulsd xmm1, xmm5
    
    # Load B[i,j,k] and add
    movsd xmm0, [r15 + rcx*8]
    addsd xmm0, xmm1
    
    # Store A[i,j,k]
    movsd [r14 + rcx*8], xmm0
    
    inc r10
    jmp .loop2_k
    
.loop2_k_end:
    inc r9
    jmp .loop2_j
    
.loop2_j_end:
    inc r8
    jmp .loop2_i
    
.loop2_i_end:
    
    dec r12
    jnz .tstep_loop
    
.exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
    .align 8
.oneEighth:
    .double 0.125
