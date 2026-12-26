.globl bicg
bicg:
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # [rsp] = return address, [rsp + 8] = r (7th argument)
    
    # Save 7th argument before stack modifications
    movq 8(%rsp), %r10
    
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Initialize s[0..m-1] = 0.0
    xorpd %xmm0, %xmm0
    xorq %r11, %r11
    
init_s:
    cmpq %rdi, %r11
    jge init_done
    movsd %xmm0, (%rcx, %r11, 8)
    incq %r11
    jmp init_s
    
init_done:
    # Main loop over rows (i = 0 to n-1)
    xorq %r12, %r12
    
loop_i:
    cmpq %rsi, %r12
    jge end
    
    # Load r[i]
    movsd (%r10, %r12, 8), %xmm1
    
    # Initialize q[i] = 0.0
    movsd %xmm0, (%r8, %r12, 8)
    
    # Inner loop over columns (j = 0 to m-1)
    xorq %r13, %r13
    
loop_j:
    cmpq %rdi, %r13
    jge loop_i_next
    
    # Compute index i*m + j in r14
    movq %r12, %r14
    imulq %rdi, %r14
    addq %r13, %r14
    
    # Load A[i*m + j]
    movsd (%rdx, %r14, 8), %xmm2
    
    # s[j] += r[i] * A[i*m + j]
    movsd (%rcx, %r13, 8), %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rcx, %r13, 8)
    
    # q[i] += A[i*m + j] * p[j]
    movsd (%r9, %r13, 8), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    movsd (%r8, %r12, 8), %xmm3
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r8, %r12, 8)
    
    incq %r13
    jmp loop_j
    
loop_i_next:
    incq %r12
    jmp loop_i
    
end:
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    retq
