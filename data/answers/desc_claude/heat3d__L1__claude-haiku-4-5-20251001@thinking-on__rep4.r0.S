.section .rodata
.align 8
const_0_125: .double 0.125
const_0_25: .double 0.25

.text
.align 16
.globl heat3d
heat3d:
    push rbp
    mov rbp, rsp
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    test rdi, rdi
    jle .done
    
    mov r15, rdi       # tsteps
    mov r14, rsi       # n
    mov r13, rdx       # A
    mov r12, rcx       # B
    
    # Precompute strides
    mov r10, r14
    imul r10, r14
    shl r10, 3         # r10 = n*n*8 (stride for i+1)
    
    mov r11, r14
    shl r11, 3         # r11 = n*8 (stride for j+1)
    
    # Load constants
    movsd xmm14, [rip + const_0_125]
    movsd xmm15, [rip + const_0_25]
    
.ts_loop:
    # Pass 1: B[i,j,k] = 0.25*A[i,j,k] + 0.125*(sum of 6 neighbors)
    mov r8, 1
    
.i_loop_1:
    mov rax, r14
    sub rax, 1         # rax = n - 1
    cmp r8, rax
    jge .pass1_done
    
    mov r9, 1
    
.j_loop_1:
    cmp r9, rax
    jge .j_done_1
    
    mov rcx, 1
    
.k_loop_1:
    cmp rcx, rax
    jge .k_done_1
    
    # Compute byte offset for (i,j,k): ((i*n + j)*n + k)*8
    mov rbx, r8
    imul rbx, r14
    add rbx, r9
    imul rbx, r14
    add rbx, rcx
    shl rbx, 3
    
    # Load A[i,j,k]
    movsd xmm0, [r13 + rbx]
    
    # Sum the 6 neighbors
    xorpd xmm1, xmm1   # Clear xmm1
    addsd xmm1, [r13 + rbx + r10]  # A[i+1,j,k]
    addsd xmm1, [r13 + rbx - r10]  # A[i-1,j,k]
    addsd xmm1, [r13 + rbx + r11]  # A[i,j+1,k]
    addsd xmm1, [r13 + rbx - r11]  # A[i,j-1,k]
    addsd xmm1, [r13 + rbx + 8]    # A[i,j,k+1]
    addsd xmm1, [r13 + rbx - 8]    # A[i,j,k-1]
    
    # B[i,j,k] = 0.25*A[i,j,k] + 0.125*sum
    movsd xmm2, xmm0
    mulsd xmm2, xmm15
    movsd xmm3, xmm1
    mulsd xmm3, xmm14
    addsd xmm2, xmm3
    
    movsd [r12 + rbx], xmm2
    
    inc rcx
    jmp .k_loop_1
    
.k_done_1:
    inc r9
    jmp .j_loop_1
    
.j_done_1:
    inc r8
    jmp .i_loop_1
    
.pass1_done:
    
    # Pass 2: A[i,j,k] = 0.25*B[i,j,k] + 0.125*(sum of 6 neighbors)
    mov r8, 1
    
.i_loop_2:
    mov rax, r14
    sub rax, 1
    cmp r8, rax
    jge .pass2_done
    
    mov r9, 1
    
.j_loop_2:
    cmp r9, rax
    jge .j_done_2
    
    mov rcx, 1
    
.k_loop_2:
    cmp rcx, rax
    jge .k_done_2
    
    # Compute byte offset
    mov rbx, r8
    imul rbx, r14
    add rbx, r9
    imul rbx, r14
    add rbx, rcx
    shl rbx, 3
    
    # Load B[i,j,k]
    movsd xmm0, [r12 + rbx]
    
    # Sum the 6 neighbors
    xorpd xmm1, xmm1
    addsd xmm1, [r12 + rbx + r10]
    addsd xmm1, [r12 + rbx - r10]
    addsd xmm1, [r12 + rbx + r11]
    addsd xmm1, [r12 + rbx - r11]
    addsd xmm1, [r12 + rbx + 8]
    addsd xmm1, [r12 + rbx - 8]
    
    # A[i,j,k] = 0.25*B[i,j,k] + 0.125*sum
    movsd xmm2, xmm0
    mulsd xmm2, xmm15
    movsd xmm3, xmm1
    mulsd xmm3, xmm14
    addsd xmm2, xmm3
    
    movsd [r13 + rbx], xmm2
    
    inc rcx
    jmp .k_loop_2
    
.k_done_2:
    inc r9
    jmp .j_loop_2
    
.j_done_2:
    inc r8
    jmp .i_loop_2
    
.pass2_done:
    
    dec r15
    jnz .ts_loop
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
