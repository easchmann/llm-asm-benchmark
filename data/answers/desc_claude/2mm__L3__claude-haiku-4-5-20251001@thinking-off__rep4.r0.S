.globl mm2
.type mm2, @function

mm2:
    # Arguments:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # r8 = tmp (ni x nj)
    # r9 = A (ni x nk)
    # r10 = B (nk x nj)
    # r11 = C (nj x nl)
    # rax = D (ni x nl)
    
    # Save registers
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Load D from stack (it's the 6th argument after the 5 registers)
    mov rax, [rbp + 16]
    
    # Preserve alpha and beta
    movsd [rbp - 8], xmm0  # Save alpha
    movsd [rbp - 16], xmm1 # Save beta
    
    # First, compute tmp = alpha * (A * B)
    # tmp is ni x nj matrix
    
    # Zero out tmp
    xorpd xmm2, xmm2
    mov r12, 0             # i counter for zeroing
    
zeroing_loop:
    cmp r12, rdi           # i < ni
    jge zeroing_done
    mov r13, 0             # j counter
    
zeroing_inner:
    cmp r13, rsi           # j < nj
    jge zeroing_next_i
    
    mov r14, r12
    imul r14, rsi
    add r14, r13
    imul r14, 8
    movsd xmm2, [rbp - 16] # xmm2 = 0.0
    movsd [r8 + r14], xmm2
    
    inc r13
    jmp zeroing_inner
    
zeroing_next_i:
    inc r12
    jmp zeroing_loop
    
zeroing_done:
    # Now compute tmp = A * B
    # for i in 0..ni: for j in 0..nj: for k in 0..nk: tmp[i][j] += A[i][k] * B[k][j]
    
    mov r12, 0             # i
    
outer_loop:
    cmp r12, rdi           # i < ni
    jge outer_done
    
    mov r13, 0             # j
    
middle_loop:
    cmp r13, rsi           # j < nj
    jge middle_done
    
    mov r14, 0             # k
    xorpd xmm2, xmm2      # accumulator for tmp[i][j]
    
    # Compute tmp[i][j] = sum over k of A[i][k] * B[k][j]
inner_loop:
    cmp r14, rdx           # k < nk
    jge inner_done
    
    # Load A[i][k]
    mov r15, r12
    imul r15, rdx
    add r15, r14
    imul r15, 8
    movsd xmm3, [r9 + r15]
    
    # Load B[k][j]
    mov r15, r14
    imul r15, rsi
    add r15, r13
    imul r15, 8
    movsd xmm4, [r10 + r15]
    
    # Multiply and accumulate
    mulsd xmm4, xmm3
    addsd xmm2, xmm4
    
    inc r14
    jmp inner_loop
    
inner_done:
    # Store tmp[i][j] = alpha * accumulated value
    movsd xmm3, [rbp - 8]  # Load alpha
    mulsd xmm2, xmm3
    
    mov r15, r12
    imul r15, rsi
    add r15, r13
    imul r15, 8
    movsd [r8 + r15], xmm2
    
    inc r13
    jmp middle_loop
    
middle_done:
    inc r12
    jmp outer_loop
    
outer_done:
    # Now compute D = beta * D + tmp * C
    # for i in 0..ni: for l in 0..nl: D[i][l] = beta * D[i][l] + sum_j(tmp[i][j] * C[j][l])
    
    mov r12, 0             # i
    
d_outer_loop:
    cmp r12, rdi           # i < ni
    jge d_outer_done
    
    mov r13, 0             # l
    
d_middle_loop:
    cmp r13, rcx           # l < nl
    jge d_middle_done
    
    # Load D[i][l]
    mov r14, r12
    imul r14, rcx
    add r14, r13
    imul r14, 8
    movsd xmm2, [rax + r14]
    
    # Scale by beta
    movsd xmm3, [rbp - 16] # Load beta
    mulsd xmm2, xmm3
    
    # Add tmp[i][j] * C[j][l] for all j
    mov r15, 0             # j
    
d_inner_loop:
    cmp r15, rsi           # j < nj
    jge d_inner_done
    
    # Load tmp[i][j]
    mov rbx, r12
    imul rbx, rsi
    add rbx, r15
    imul rbx, 8
    movsd xmm3, [r8 + rbx]
    
    # Load C[j][l]
    mov rbx, r15
    imul rbx, rcx
    add rbx, r13
    imul rbx, 8
    movsd xmm4, [r11 + rbx]
    
    # Multiply and accumulate
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp d_inner_loop
    
d_inner_done:
    # Store D[i][l]
    mov r14, r12
    imul r14, rcx
    add r14, r13
    imul r14, 8
    movsd [rax + r14], xmm2
    
    inc r13
    jmp d_middle_loop
    
d_middle_done:
    inc r12
    jmp d_outer_loop
    
d_outer_done:
    # Restore registers and return
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
