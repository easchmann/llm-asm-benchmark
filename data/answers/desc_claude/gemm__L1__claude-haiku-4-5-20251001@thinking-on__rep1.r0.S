.globl gemm
.type gemm, @function

gemm:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save arguments to registers
    mov r10, rdi        # r10 = ni
    mov r11, rsi        # r11 = nj
    mov r12, rdx        # r12 = nk
    mov r13, rcx        # r13 = C (pointer)
    mov r14, r8         # r14 = A (pointer)
    mov r15, r9         # r15 = B (pointer)
    
    # xmm0 = alpha, xmm1 = beta (from calling convention)
    # Broadcast beta to ymm5
    vbroadcastsd ymm5, xmm1
    
    # Main loop over rows
    xor r8d, r8d        # i = 0
.loop_i:
    cmp r8, r10
    jge .done
    
    # Compute offset for row i: offset = i * nj
    mov rax, r8
    imul rax, r11
    
    # Step 1: Scale C[i][:] by beta
    xor ecx, ecx        # j = 0
.scale_loop:
    cmp rcx, r11
    jge .scale_done
    
    mov rbx, r11
    sub rbx, rcx
    cmp rbx, 4
    jl .scale_scalar
    
    # AVX path: process 4 doubles
    vmovupd ymm2, [r13 + rax*8 + rcx*8]
    vmulpd ymm2, ymm2, ymm5
    vmovupd [r13 + rax*8 + rcx*8], ymm2
    add rcx, 4
    jmp .scale_loop
    
.scale_scalar:
    # Scalar path: process 1 double
    movsd xmm2, [r13 + rax*8 + rcx*8]
    mulsd xmm2, xmm1
    movsd [r13 + rax*8 + rcx*8], xmm2
    inc rcx
    jmp .scale_loop
    
.scale_done:
    # Step 2: For each k, add alpha * A[i][k] * B[k][:] to C[i][:]
    xor r9d, r9d        # k = 0
.loop_k:
    cmp r9, r12
    jge .next_i
    
    # Load A[i*nk + k]
    mov rbx, r8
    imul rbx, r12
    add rbx, r9
    movsd xmm2, [r14 + rbx*8]
    
    # Multiply by alpha
    mulsd xmm2, xmm0
    
    # Broadcast to ymm2
    vbroadcastsd ymm2, xmm2
    
    # Process columns
    xor ecx, ecx        # j = 0
.loop_j:
    cmp rcx, r11
    jge .next_k
    
    mov rbx, r11
    sub rbx, rcx
    cmp rbx, 4
    jl .j_scalar
    
    # AVX path: process 4 doubles
    mov rbx, r9
    imul rbx, r11
    add rbx, rcx
    
    vmovupd ymm3, [r15 + rbx*8]
    vmulpd ymm3, ymm3, ymm2
    vmovupd ymm4, [r13 + rax*8 + rcx*8]
    vaddpd ymm4, ymm4, ymm3
    vmovupd [r13 + rax*8 + rcx*8], ymm4
    
    add rcx, 4
    jmp .loop_j
    
.j_scalar:
    # Scalar path: process 1 double
    mov rbx, r9
    imul rbx, r11
    add rbx, rcx
    
    movsd xmm3, [r15 + rbx*8]
    mulsd xmm3, xmm2
    movsd xmm4, [r13 + rax*8 + rcx*8]
    addsd xmm4, xmm3
    movsd [r13 + rax*8 + rcx*8], xmm4
    
    inc rcx
    jmp .loop_j
    
.next_k:
    inc r9
    jmp .loop_k
    
.next_i:
    inc r8
    jmp .loop_i
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
