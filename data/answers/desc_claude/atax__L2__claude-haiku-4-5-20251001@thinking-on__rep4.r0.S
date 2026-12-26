.globl atax
atax:
    # m = rdi, n = rsi, A = rdx, x = rcx, y = r8, tmp = r9
    
    push rbp
    mov rbp, rsp
    push r12
    
    # Step 1: tmp = A x
    xor r10, r10        # i = 0 (loop over m)
.L1_loop_i:
    cmp r10, rdi        # if i >= m, break
    jge .L1_done
    
    xorpd xmm0, xmm0    # accumulator = 0.0
    xor r11, r11        # j = 0 (loop over n)
    
.L1_loop_j:
    cmp r11, rsi        # if j >= n, break
    jge .L1_sum_done
    
    # Compute index i*n + j
    mov r12, r10        # r12 = i
    imul r12, rsi       # r12 = i*n
    add r12, r11        # r12 = i*n + j
    
    movsd xmm1, [rdx + r12*8]  # load A[i*n + j]
    movsd xmm2, [rcx + r11*8]  # load x[j]
    mulsd xmm1, xmm2    # A[i*n + j] * x[j]
    addsd xmm0, xmm1    # accumulator += A[i*n + j] * x[j]
    
    inc r11
    jmp .L1_loop_j
    
.L1_sum_done:
    movsd [r9 + r10*8], xmm0  # tmp[i] = accumulator
    inc r10
    jmp .L1_loop_i
    
.L1_done:
    # Step 2: y = A^T tmp
    xor r10, r10        # j = 0 (loop over n)
    
.L2_loop_j:
    cmp r10, rsi        # if j >= n, break
    jge .L2_done
    
    xorpd xmm0, xmm0    # accumulator = 0.0
    xor r11, r11        # i = 0 (loop over m)
    
.L2_loop_i:
    cmp r11, rdi        # if i >= m, break
    jge .L2_sum_done
    
    # Compute index i*n + j
    mov r12, r11        # r12 = i
    imul r12, rsi       # r12 = i*n
    add r12, r10        # r12 = i*n + j
    
    movsd xmm1, [rdx + r12*8]  # load A[i*n + j]
    movsd xmm2, [r9 + r11*8]   # load tmp[i]
    mulsd xmm1, xmm2    # A[i*n + j] * tmp[i]
    addsd xmm0, xmm1    # accumulator += A[i*n + j] * tmp[i]
    
    inc r11
    jmp .L2_loop_i
    
.L2_sum_done:
    movsd [r8 + r10*8], xmm0  # y[j] = accumulator
    inc r10
    jmp .L2_loop_j
    
.L2_done:
    pop r12
    pop rbp
    ret
