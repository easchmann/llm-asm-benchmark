    .globl syrk
    .type syrk, @function

syrk:
    # System V x86-64 calling convention:
    # rdi = n
    # rsi = m
    # rdx = alpha (lower 64 bits in xmm0? No, double is passed in xmm0)
    # Wait, System V: first 6 integer args in rdi, rsi, rdx, rcx, r8, r9
    # First 8 floating point args in xmm0-xmm7
    # 
    # Function signature: void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    #
    # n -> rdi
    # m -> rsi
    # alpha -> xmm0
    # beta -> xmm1
    # C -> rdx
    # A -> rcx
    #
    # Note: In System V, double arguments are passed in XMM registers.
    # The first double arg (alpha) goes in xmm0
    # The second double arg (beta) goes in xmm1
    # Integer args: n in rdi, m in rsi
    # Pointer args: C in rdx, A in rcx
    
    # Save callee-saved registers if we use them
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load arguments
    movq %rdi, %r12   # n
    movq %rsi, %r13   # m
    movapd %xmm0, %xmm2  # alpha
    movapd %xmm1, %xmm3  # beta
    movq %rdx, %r14   # C
    movq %rcx, %r15   # A
    
    # If n <= 0, just return (though problem says n >= 1)
    cmpq $0, %r12
    jle .done
    
    # Main loop over i from 0 to n-1
    xorq %rax, %rax   # i = 0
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
    # We can use a loop or unroll
    movq %rax, %r11   # j = 0, loop counter
.mul_loop:
    cmpq %rax, %r11
    jg .mul_done
    movsd 0(%rbx, %r11, 8), %xmm4
    mulpd %xmm3, %xmm4   # beta * C[i*n+j] -- wait, mulpd multiplies both elements
    # Better: use mulsd
    mulsd %xmm3, %xmm4
    movsd %xmm4, 0(%rbx, %r11, 8)
    addq $1, %r11
    jmp .mul_loop
.mul_done:
    
    # Now for each k from 0 to m-1, add alpha * A[i*m+k] * A[j*m+k]
    # A[i*m + k] is the same for all j in the inner loop
    # So we can load A[i*m+k] once per k
    
    xorq %r10, %r10   # k = 0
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
    xorq %r11, %r11   # j = 0
    .j_loop:
    cmpq %rax, %r11
    jg .j_done
    
    # Load A[j*m + k]
    movq %r11, %r8
    imulq %r13, %r8    # r8 = j * m
    addq %r10, %r8     # r8 = j*m + k
    movsd 0(%r15, %r8, 8), %xmm6   # A[j*m+k]
    
    # Compute alpha * A[i*m+k] * A[j*m+k]
    mulpd %xmm5, %xmm6   # A[i*m+k] * A[j*m+k] (xmm6)
    mulpd %xmm2, %xmm6   # alpha * (A[i*m+k] * A[j*m+k])
    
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
