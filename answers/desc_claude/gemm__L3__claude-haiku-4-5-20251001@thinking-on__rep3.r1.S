.globl gemm
gemm:
    # Function arguments (System V AMD64 ABI):
    # rdi: ni
    # rsi: nj
    # rdx: nk
    # xmm0: alpha (double)
    # xmm1: beta (double)
    # rcx: C pointer (output)
    # r8: A pointer (input)
    # r9: B pointer (input)
    
    # Save callee-saved register
    push %r12
    
    # Outer loop: for i in 0..ni-1
    xor %r10, %r10        # i = 0
.loop_i:
    cmp %rdi, %r10
    jge .done
    
    # Middle loop: for j in 0..nj-1
    xor %r11, %r11        # j = 0
.loop_j:
    cmp %rsi, %r11
    jge .next_i
    
    # Calculate C index: i * nj + j
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    
    # Load C[i*nj + j] and multiply by beta
    movsd (%rcx, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    
    # Inner loop: for k in 0..nk-1
    xor %r12, %r12        # k = 0
.loop_k:
    cmp %rdx, %r12
    jge .store_result
    
    # Calculate A index: i * nk + k
    mov %r10, %rax
    imul %rdx, %rax
    add %r12, %rax
    
    # Load A[i*nk + k]
    movsd (%r8, %rax, 8), %xmm3
    
    # Calculate B index: k * nj + j (reuse rax)
    mov %r12, %rax
    imul %rsi, %rax
    add %r11, %rax
    
    # Load B[k*nj + j]
    movsd (%r9, %rax, 8), %xmm4
    
    # Compute alpha * A[i*nk + k] * B[k*nj + j]
    mulsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    
    # Accumulate result
    addsd %xmm3, %xmm2
    
    inc %r12
    jmp .loop_k
    
.store_result:
    # Calculate C index: i * nj + j
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    
    # Store result back to C
    movsd %xmm2, (%rcx, %rax, 8)
    
    inc %r11
    jmp .loop_j
    
.next_i:
    inc %r10
    jmp .loop_i
    
.done:
    pop %r12
    ret
