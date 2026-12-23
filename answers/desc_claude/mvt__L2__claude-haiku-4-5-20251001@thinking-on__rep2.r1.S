.globl mvt

.text
mvt:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A
    
    # First, compute x1 = x1 + A * y_1
    xor %r10, %r10          # i = 0
    
loop_x1_i:
    cmp %rdi, %r10
    jge end_x1
    
    vxorpd %ymm0, %ymm0, %ymm0  # ymm0 for AVX accumulation
    vxorpd %xmm3, %xmm3, %xmm3  # xmm3 for scalar accumulation
    
    mov %r10, %r11
    imul %rdi, %r11         # r11 = i * n
    
    xor %r12, %r12          # j = 0
    
loop_x1_j:
    cmp %rdi, %r12
    jge end_x1_j
    
    # Check how many elements are left
    mov %rdi, %r13
    sub %r12, %r13          # r13 = n - j
    
    cmp $4, %r13
    jl loop_x1_scalar
    
    # Load 4 elements from A and y_1 and multiply
    mov %r11, %r14
    add %r12, %r14          # r14 = i*n + j
    
    vmovupd (%r9, %r14, 8), %ymm1
    vmovupd (%rcx, %r12, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $4, %r12
    jmp loop_x1_j
    
loop_x1_scalar:
    # Process one scalar element
    mov %r11, %r14
    add %r12, %r14          # r14 = i*n + j
    
    vmovsd (%r9, %r14, 8), %xmm1
    vmovsd (%rcx, %r12, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    
    inc %r12
    jmp loop_x1_j
    
end_x1_j:
    # Reduce the ymm0 accumulator
    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    # Add the scalar accumulator
    vaddsd %xmm3, %xmm0, %xmm0
    
    # Add to x1[i]
    vmovsd (%rsi, %r10, 8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%rsi, %r10, 8)
    
    inc %r10
    jmp loop_x1_i
    
end_x1:
    # Now compute x2 = x2 + A^T * y_2
    xor %r10, %r10          # j = 0
    
loop_x2_j:
    cmp %rdi, %r10
    jge end_x2
    
    # Compute dot product: sum(A[i*n+j] * y_2[i] for i in 0..n-1)
    vxorpd %xmm0, %xmm0, %xmm0  # accumulator
    
    xor %r12, %r12          # i = 0
    
loop_x2_i:
    cmp %rdi, %r12
    jge end_x2_i
    
    # Process one scalar element
    mov %r12, %r13
    imul %rdi, %r13         # r13 = i * n
    add %r10, %r13          # r13 = i*n + j
    
    vmovsd (%r9, %r13, 8), %xmm1
    vmovsd (%r8, %r12, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %r12
    jmp loop_x2_i
    
end_x2_i:
    # Add to x2[j]
    vmovsd (%rdx, %r10, 8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%rdx, %r10, 8)
    
    inc %r10
    jmp loop_x2_j
    
end_x2:
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
