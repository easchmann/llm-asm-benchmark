.globl heat3d
heat3d:
    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    
    push rbp
    mov rbp, rsp
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save parameters in callee-saved registers
    mov r12, rdi        # r12 = tsteps
    mov r13, rsi        # r13 = n
    mov r14, rdx        # r14 = A
    mov r15, rcx        # r15 = B
    
    # Main time-stepping loop
    xor r10, r10        # r10 = time step counter
.time_loop:
    cmp r10, r12
    jge .time_done
    
    # First half: B = A + 0.125 * stencil(A)
    mov r11, 1          # i = 1
.loop_i1:
    mov rax, r13
    sub rax, 1          # rax = n - 1
    cmp r11, rax
    jge .loop_i1_end
    
    mov rbx, 1          # j = 1
.loop_j1:
    cmp rbx, rax
    jge .loop_j1_end
    
    mov rcx, 1          # k = 1
.loop_k1:
    cmp rcx, rax
    jge .loop_k1_end
    
    # Compute byte offset: (i*n + j)*n + k) * 8
    mov rdx, r11
    mov r8, r13
    imul r8, r13        # r8 = n*n
    shl r8, 3           # r8 = n*n*8
    imul rdx, r8        # rdx = i * n*n*8
    
    mov r8, rbx
    mov r9, r13
    shl r9, 3           # r9 = n*8
    imul r8, r9         # r8 = j*n*8
    add rdx, r8
    
    mov r8, rcx
    shl r8, 3           # r8 = k*8
    add rdx, r8         # rdx = byte offset
    
    # Load A[i,j,k]
    movsd xmm0, [r14 + rdx]
    
    # Recompute strides for memory access
    mov r8, r13
    imul r8, r13
    shl r8, 3           # r8 = n*n*8 (i-stride)
    
    mov r9, r13
    shl r9, 3           # r9 = n*8 (j-stride)
    
    # Compute D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    movsd xmm1, [r14 + rdx + r8]    # A[i+1,j,k]
    movsd xmm2, [r14 + rdx - r8]    # A[i-1,j,k]
    addsd xmm1, xmm2
    movsd xmm2, xmm0
    addsd xmm2, xmm2                # 2*A[i,j,k]
    subsd xmm1, xmm2                # D_i
    
    # Compute D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    movsd xmm2, [r14 + rdx + r9]    # A[i,j+1,k]
    movsd xmm3, [r14 + rdx - r9]    # A[i,j-1,k]
    addsd xmm2, xmm3
    movsd xmm3, xmm0
    addsd xmm3, xmm3                # 2*A[i,j,k]
    subsd xmm2, xmm3                # D_j
    
    # Compute D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    movsd xmm3, [r14 + rdx + 8]     # A[i,j,k+1]
    movsd xmm4, [r14 + rdx - 8]     # A[i,j,k-1]
    addsd xmm3, xmm4
    movsd xmm4, xmm0
    addsd xmm4, xmm4                # 2*A[i,j,k]
    subsd xmm3, xmm4                # D_k
    
    # Sum the three stencil components
    addsd xmm1, xmm2
    addsd xmm1, xmm3                # D_i + D_j + D_k
    
    # Multiply by 0.125
    movsd xmm2, [rel factor_125]
    mulsd xmm1, xmm2
    
    # B[i,j,k] = A[i,j,k] + 0.125 * (D_i + D_j + D_k)
    addsd xmm0, xmm1
    movsd [r15 + rdx], xmm0
    
    inc rcx
    jmp .loop_k1
.loop_k1_end:
    inc rbx
    jmp .loop_j1
.loop_j1_end:
    inc r11
    jmp .loop_i1
.loop_i1_end:
    
    # Second half: A = B + 0.125 * stencil(B)
    mov r11, 1          # i = 1
.loop_i2:
    mov rax, r13
    sub rax, 1          # rax = n - 1
    cmp r11, rax
    jge .loop_i2_end
    
    mov rbx, 1          # j = 1
.loop_j2:
    cmp rbx, rax
    jge .loop_j2_end
    
    mov rcx, 1          # k = 1
.loop_k2:
    cmp rcx, rax
    jge .loop_k2_end
    
    # Compute byte offset
    mov rdx, r11
    mov r8, r13
    imul r8, r13
    shl r8, 3
    imul rdx, r8
    
    mov r8, rbx
    mov r9, r13
    shl r9, 3
    imul r8, r9
    add rdx, r8
    
    mov r8, rcx
    shl r8, 3
    add rdx, r8
    
    # Load B[i,j,k]
    movsd xmm0, [r15 + rdx]
    
    # Recompute strides
    mov r8, r13
    imul r8, r13
    shl r8, 3           # r8 = n*n*8
    
    mov r9, r13
    shl r9, 3           # r9 = n*8
    
    # Compute D_i on B
    movsd xmm1, [r15 + rdx + r8]
    movsd xmm2, [r15 + rdx - r8]
    addsd xmm1, xmm2
    movsd xmm2, xmm0
    addsd xmm2, xmm2
    subsd xmm1, xmm2
    
    # Compute D_j on B
    movsd xmm2, [r15 + rdx + r9]
    movsd xmm3, [r15 + rdx - r9]
    addsd xmm2, xmm3
    movsd xmm3, xmm0
    addsd xmm3, xmm3
    subsd xmm2, xmm3
    
    # Compute D_k on B
    movsd xmm3, [r15 + rdx + 8]
    movsd xmm4, [r15 + rdx - 8]
    addsd xmm3, xmm4
    movsd xmm4, xmm0
    addsd xmm4, xmm4
    subsd xmm3, xmm4
    
    # Sum
    addsd xmm1, xmm2
    addsd xmm1, xmm3
    
    # Scale by 0.125
    movsd xmm2, [rel factor_125]
    mulsd xmm1, xmm2
    
    # A[i,j,k] = B[i,j,k] + 0.125 * (D_i + D_j + D_k)
    addsd xmm0, xmm1
    movsd [r14 + rdx], xmm0
    
    inc rcx
    jmp .loop_k2
.loop_k2_end:
    inc rbx
    jmp .loop_j2
.loop_j2_end:
    inc r11
    jmp .loop_i2
.loop_i2_end:
    
    inc r10
    jmp .time_loop
.time_done:
    
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 8
factor_125: .double 0.125
