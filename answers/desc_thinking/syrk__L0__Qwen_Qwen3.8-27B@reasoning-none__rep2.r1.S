	.globl syrk
	.type syrk, @function

syrk:
    # System V x86-64 calling convention:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C
    # rcx = A
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load arguments into dedicated registers
    movq %rdi, %r12   # r12 = n
    movq %rsi, %r13   # r13 = m
    movq %rdx, %r14   # r14 = C
    movq %rcx, %r15   # r15 = A
    
    # Save alpha and beta (we'll use xmm2 and xmm3)
    # Note: alpha is in xmm0, beta in xmm1
    # We can use them directly, but let's be safe and keep them in xmm0/xmm1
    
    # If n <= 0, just return (though problem says n >= 1)
    cmpq $0, %r12
    jle .done
    
    # Main loop over i from 0 to n-1
    xorq %rax, %rax   # rax = i = 0
.loop_i:
    cmpq %rax, %r12
    jge .done_i
    
    # For row i, we need to update C[i*n + 0] through C[i*n + i]
    # First: multiply by beta
    # C_row = C + (i * n) * 8
    movq %rax, %rbx
    imulq %r12, %rbx    # rbx = i * n
    leaq 0(%r14, %rbx, 8), %rbx  # rbx = &C[i*n]
    
    # Multiply C[i*n + j] by beta for j = 0 to i
    # We use a loop for each element
    xorq %r11, %r11   # r11 = j = 0
.mul_loop:
    cmpq %rax, %r11
    jg .mul_done
    movsd 0(%rbx, %r11, 8), %xmm4
    mulsd %xmm1, %xmm4   # beta * C[i*n+j]
    movsd %xmm4, 0(%rbx, %r11, 8)
    addq $1, %r11
    jmp .mul_loop
.mul_done:
    
    # Now for each k from 0 to m-1, add alpha * A[i*m+k] * A[j*m+k]
    # A[i*m + k] is the same for all j in the inner loop
    # So we can load A[i*m+k] once per k
    
    xorq %r10, %r10   # r10 = k = 0
.loop_k:
    cmpq %r13, %r10
    jge .k_done
    
    # Load A[i*m + k]
    # A + (i*m + k) * 8
    movq %rax, %r9
    imulq %r13, %r9    # r9 = i * m
    addq %r10, %r9     # r9 = i*m + k
    movsd 0(%r15, %r9, 8), %xmm5   # A[i*m+k]
    
    # For each j from 0 to i:
    # C[i*n+j] += alpha * A[i*m+k] * A[j*m+k]
    xorq %r11, %r11   # r11 = j = 0
    .j_loop:
    cmpq %rax, %r11
    jg .j_done
    
    # Load A[j*m + k]
    movq %r11, %r8
    imulq %r13, %r8    # r8 = j * m
    addq %r10, %r8     # r8 = j*m + k
    movsd 0(%r15, %r8, 8), %xmm6   # A[j*m+k]
    
    # Compute alpha * A[i*m+k] * A[j*m+k]
    # First: A[i*m+k] * A[j*m+k]
    mulsd %xmm5, %xmm6   # xmm6 = A[i*m+k] * A[j*m+k]
    # Then multiply by alpha
    mulsd %xmm0, %xmm6   # xmm6 = alpha * A[i*m+k] * A[j*m+k]
    
    # C[i*n+j] += result
    movsd 0(%rbx, %r11, 8), %xmm4
    addsd %xmm6, %xmm4
    movsd %xmm4, 0(%rbx, %r11, 8)
    
    addq $1, %r11
    jmp .j_loop
    .j_done:
    
    addq $1, %r10
    jmp .loop_k
    .k_done:
    
    addq $1, %rax
    jmp .loop_i
.done_i:
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

	.size syrk, .-syrk
