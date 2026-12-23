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
    
    pushq %r12
    pushq %r13
    pushq %r14
    
    testq %rdi, %rdi        # if n <= 0, return
    jle done
    
    # First loop: x1[i] += sum_j(A[i*n + j] * y_1[j])
    xorq %r10, %r10         # i = 0
    
loop1_i:
    cmpq %rdi, %r10         # if i >= n, break
    jge loop1_end
    
    # Load x1[i]
    movsd (%rsi, %r10, 8), %xmm0
    
    # Compute sum_j(A[i*n + j] * y_1[j])
    xorpd %xmm1, %xmm1      # scalar sum = 0
    vxorpd %ymm4, %ymm4, %ymm4  # vector sum = 0
    
    movq %r10, %r11         # r11 = i
    imulq %rdi, %r11        # r11 = i*n
    
    # Vectorized inner loop for groups of 4
    movq %rdi, %r12
    shrq $2, %r12           # r12 = n / 4
    xorq %r13, %r13         # j = 0
    
loop1_j_vec:
    testq %r12, %r12
    jz loop1_j_scalar
    
    # Load 4 elements from A[i*n + j..j+3]
    movq %r11, %rax         # rax = i*n
    addq %r13, %rax         # rax = i*n + j
    vmovupd (%r9, %rax, 8), %ymm2
    
    # Load 4 elements from y_1[j..j+3]
    vmovupd (%rcx, %r13, 8), %ymm3
    
    # Multiply and accumulate
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4
    
    addq $4, %r13           # j += 4
    decq %r12
    jmp loop1_j_vec
    
loop1_j_scalar:
    # Handle remaining elements (< 4)
    movq %rdi, %r12
    andq $3, %r12           # r12 = n % 4
    movq %r13, %r14         # r14 = j
    
loop1_j_scalar_loop:
    testq %r12, %r12
    jz loop1_j_done
    
    # A[i*n + j]
    movq %r11, %rax         # rax = i*n
    addq %r14, %rax         # rax = i*n + j
    movsd (%r9, %rax, 8), %xmm2
    
    # y_1[j]
    movsd (%rcx, %r14, 8), %xmm3
    
    # multiply and add
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r14
    decq %r12
    jmp loop1_j_scalar_loop
    
loop1_j_done:
    # Sum the 4 doubles in ymm4 horizontally
    vextractf128 $1, %ymm4, %xmm2
    vaddpd %xmm2, %xmm4, %xmm4
    movhlps %xmm4, %xmm2
    addsd %xmm2, %xmm4
    
    # Add both sums
    addsd %xmm4, %xmm1
    
    # Add to x1[i]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi, %r10, 8)
    
    incq %r10
    jmp loop1_i
    
loop1_end:
    vzeroupper              # Clear upper bits of YMM registers
    
    # Second loop: x2[i] += sum_j(A[j*n + i] * y_2[j])
    xorq %r10, %r10         # i = 0
    
loop2_i:
    cmpq %rdi, %r10         # if i >= n, break
    jge loop2_end
    
    # Load x2[i]
    movsd (%rdx, %r10, 8), %xmm0
    
    # Compute sum_j(A[j*n + i] * y_2[j])
    xorpd %xmm1, %xmm1      # sum = 0
    
    xorq %r12, %r12         # j = 0
    
loop2_j:
    cmpq %rdi, %r12         # if j >= n, break
    jge loop2_j_end
    
    # A[j*n + i]
    movq %r12, %rax         # rax = j
    imulq %rdi, %rax        # rax = j*n
    addq %r10, %rax         # rax = j*n + i
    movsd (%r9, %rax, 8), %xmm2
    
    # y_2[j]
    movsd (%r8, %r12, 8), %xmm3
    
    # multiply and add
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r12
    jmp loop2_j
    
loop2_j_end:
    # Add sum to x2[i]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx, %r10, 8)
    
    incq %r10
    jmp loop2_i
    
loop2_end:
    
done:
    popq %r14
    popq %r13
    popq %r12
    ret
