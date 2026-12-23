.globl syrk
.align 16
syrk:
    # Arguments:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C (pointer)
    # rcx = A (pointer)
    
    # We need to compute: C[i][j] = beta * C[i][j] + alpha * sum(A[i][k] * A[j][k])
    # for i from 0 to n-1, j from 0 to i
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    
    # Save arguments
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = m
    movsd xmm12, xmm0   # xmm12 = alpha
    movsd xmm13, xmm1   # xmm13 = beta
    mov r14, rdx        # r14 = C
    mov r15, rcx        # r15 = A
    
    # Check if n <= 0
    cmp r12, 0
    jle .done
    
    xor r8, r8          # r8 = i (row index)
    
.loop_i:
    cmp r8, r12
    jge .done
    
    xor r9, r9          # r9 = j (column index)
    
.loop_j:
    cmp r9, r8
    jg .next_i
    
    # Compute sum of A[i][k] * A[j][k] for k = 0..m-1
    xorpd xmm2, xmm2    # xmm2 = accumulator (double)
    xor r10, r10        # r10 = k
    
    # Use vector operations if m >= 2
    cmp r13, 2
    jl .scalar_sum
    
    # Vectorized sum with AVX2 (process 2 doubles at a time)
    xorpd xmm3, xmm3    # xmm3 = accumulator for 2 values
    mov r10, r13
    shr r10, 1          # r10 = m / 2
    xor r11, r11        # r11 = k (pairs)
    
.vector_loop:
    cmp r11, r10
    jge .handle_remainder
    
    # Load A[i][2*k] and A[i][2*k+1]
    mov rax, r8
    imul rax, r13
    add rax, r11
    add rax, r11
    movupd xmm4, [r15 + rax*8]
    
    # Load A[j][2*k] and A[j][2*k+1]
    mov rax, r9
    imul rax, r13
    add rax, r11
    add rax, r11
    movupd xmm5, [r15 + rax*8]
    
    # Multiply and accumulate
    mulpd xmm4, xmm5
    addpd xmm3, xmm4
    
    inc r11
    jmp .vector_loop
    
.handle_remainder:
    # Horizontal sum of xmm3
    movapd xmm4, xmm3
    unpckhpd xmm4, xmm4
    addsd xmm3, xmm4
    movsd xmm2, xmm3
    
    # Handle odd element if m is odd
    test r13, 1
    jz .sum_done
    
    mov rax, r13
    dec rax
    mov r10, rax        # r10 = m - 1
    
    mov rax, r8
    imul rax, r13
    add rax, r10
    movsd xmm4, [r15 + rax*8]
    
    mov rax, r9
    imul rax, r13
    add rax, r10
    movsd xmm5, [r15 + rax*8]
    
    mulsd xmm4, xmm5
    addsd xmm2, xmm4
    jmp .sum_done
    
.scalar_sum:
    # Scalar loop for small m
    xor r10, r10
    
.scalar_loop:
    cmp r10, r13
    jge .sum_done
    
    mov rax, r8
    imul rax, r13
    add rax, r10
    movsd xmm3, [r15 + rax*8]
    
    mov rax, r9
    imul rax, r13
    add rax, r10
    movsd xmm4, [r15 + rax*8]
    
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r10
    jmp .scalar_loop
    
.sum_done:
    # xmm2 now contains sum of A[i][k] * A[j][k]
    # Compute: C[i][j] = beta * C[i][j] + alpha * sum
    
    mov rax, r8
    imul rax, r12
    add rax, r9
    
    # Load C[i][j]
    movsd xmm3, [r14 + rax*8]
    
    # beta * C[i][j]
    movsd xmm4, xmm13
    mulsd xmm4, xmm3
    
    # alpha * sum
    movsd xmm5, xmm12
    mulsd xmm5, xmm2
    
    # Add them
    addsd xmm4, xmm5
    
    # Store result
    movsd [r14 + rax*8], xmm4
    
    inc r9
    jmp .loop_j
    
.next_i:
    inc r8
    jmp .loop_i
    
.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
