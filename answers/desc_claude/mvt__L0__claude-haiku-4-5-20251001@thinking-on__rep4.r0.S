.globl mvt

.text
mvt:
    # Arguments:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A
    
    push rbx
    push r12
    push r13
    push r14
    
    test rdi, rdi           # if n <= 0, return
    jle done
    
    # First loop: x1[i] += sum_j(A[i*n + j] * y_1[j])
    xor r10, r10            # i = 0
    
loop1_i:
    cmp r10, rdi            # if i >= n, break
    jge loop1_end
    
    # Load x1[i]
    movsd xmm0, [rsi + r10*8]
    
    # Compute sum_j(A[i*n + j] * y_1[j])
    xorpd xmm1, xmm1        # scalar sum = 0
    vxorpd ymm4, ymm4, ymm4 # vector sum = 0
    
    mov r11, r10            # r11 = i
    imul r11, rdi           # r11 = i*n
    
    # Vectorized inner loop for groups of 4
    mov r12, rdi
    shr r12, 2              # r12 = n / 4
    xor r13, r13            # j = 0
    
loop1_j_vec:
    test r12, r12
    jz loop1_j_scalar
    
    # Load 4 elements from A[i*n + j..j+3]
    mov rax, r11            # rax = i*n
    add rax, r13            # rax = i*n + j
    vmovupd ymm2, [r9 + rax*8]
    
    # Load 4 elements from y_1[j..j+3]
    vmovupd ymm3, [rcx + r13*8]
    
    # Multiply and accumulate
    vmulpd ymm2, ymm2, ymm3
    vaddpd ymm4, ymm4, ymm2
    
    add r13, 4              # j += 4
    dec r12
    jmp loop1_j_vec
    
loop1_j_scalar:
    # Handle remaining elements (< 4)
    mov r12, rdi
    and r12, 3              # r12 = n % 4
    mov r14, r13            # r14 = j
    
loop1_j_scalar_loop:
    test r12, r12
    jz loop1_j_done
    
    # A[i*n + j]
    mov rax, r11            # rax = i*n
    add rax, r14            # rax = i*n + j
    movsd xmm2, [r9 + rax*8]
    
    # y_1[j]
    movsd xmm3, [rcx + r14*8]
    
    # multiply and add
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    
    inc r14
    dec r12
    jmp loop1_j_scalar_loop
    
loop1_j_done:
    # Sum the 4 doubles in ymm4 horizontally
    vextractf128 xmm2, ymm4, 1
    vaddpd xmm4, xmm4, xmm2
    movhlps xmm2, xmm4
    addsd xmm4, xmm2
    
    # Add both sums
    addsd xmm1, xmm4
    
    # Add to x1[i]
    addsd xmm0, xmm1
    movsd [rsi + r10*8], xmm0
    
    inc r10
    jmp loop1_i
    
loop1_end:
    vzeroupper              # Clear upper bits of YMM registers
    
    # Second loop: x2[i] += sum_j(A[j*n + i] * y_2[j])
    xor r10, r10            # i = 0
    
loop2_i:
    cmp r10, rdi            # if i >= n, break
    jge loop2_end
    
    # Load x2[i]
    movsd xmm0, [rdx + r10*8]
    
    # Compute sum_j(A[j*n + i] * y_2[j])
    xorpd xmm1, xmm1        # sum = 0
    
    xor r12, r12            # j = 0
    
loop2_j:
    cmp r12, rdi            # if j >= n, break
    jge loop2_j_end
    
    # A[j*n + i]
    mov rax, r12            # rax = j
    imul rax, rdi           # rax = j*n
    add rax, r10            # rax = j*n + i
    movsd xmm2, [r9 + rax*8]
    
    # y_2[j]
    movsd xmm3, [r8 + r12*8]
    
    # multiply and add
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    
    inc r12
    jmp loop2_j
    
loop2_j_end:
    # Add sum to x2[i]
    addsd xmm0, xmm1
    movsd [rdx + r10*8], xmm0
    
    inc r10
    jmp loop2_i
    
loop2_end:
    
done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
