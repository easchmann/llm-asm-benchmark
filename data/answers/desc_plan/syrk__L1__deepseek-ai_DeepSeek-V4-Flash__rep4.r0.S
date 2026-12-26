.globl syrk

.text

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Move arguments to callee-saved registers
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = m
    movq %rdx, %r14          # r14 = C base
    movq %rcx, %r15          # r15 = A base
    
    # Save alpha and beta in non-volatile XMM registers
    vmovapd %xmm0, %xmm10    # xmm10 = alpha
    vmovapd %xmm1, %xmm11    # xmm11 = beta
    
    # Initialize row loop counter i = 0
    xorq %r8, %r8
    
.row_loop:
    # Check if i < n
    cmpq %r12, %r8
    jge .done
    
    # Initialize column loop counter j = 0
    xorq %r9, %r9
    
.column_loop:
    # Check if j <= i
    cmpq %r8, %r9
    jg .next_row
    
    # Compute dot product for A[i][k] * A[j][k]
    # r10 = pointer to A[i][0]
    movq %r8, %rax
    imulq %r13, %rax         # rax = i * m
    leaq (%r15,%rax,8), %r10 # r10 = A + i*m*8
    
    # r11 = pointer to A[j][0]
    movq %r9, %rax
    imulq %r13, %rax         # rax = j * m
    leaq (%r15,%rax,8), %r11 # r11 = A + j*m*8
    
    # Initialize vector accumulator to zero
    vxorps %ymm4, %ymm4, %ymm4
    
    # Compute vectorizable count = m & ~3 (multiple of 4)
    movq %r13, %rbx
    andq $-4, %rbx           # rbx = m - (m % 4)
    
    # Vector loop counter k = 0
    xorq %rax, %rax
    
.vector_loop:
    # Check if k < vector_count
    cmpq %rbx, %rax
    jge .vector_done
    
    # Load 4 doubles from A[i][k..k+3]
    vmovupd (%r10,%rax,8), %ymm2
    # Load 4 doubles from A[j][k..k+3]
    vmovupd (%r11,%rax,8), %ymm3
    
    # Fused multiply-add: ymm4 += ymm2 * ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm4
    
    # Advance k by 4
    addq $4, %rax
    jmp .vector_loop
    
.vector_done:
    # Horizontal reduction of ymm4 to scalar
    # Extract upper 128 bits and add
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm5, %xmm4, %xmm4
    
    # Horizontal add within 128-bit
    vhaddpd %xmm4, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    
    # Handle remainder (m % 4 != 0)
    # rbx has vector count, remainder = m - rbx
    movq %r13, %rax
    subq %rbx, %rax          # rax = m - vector_count (0..3)
    testq %rax, %rax
    jz .remainder_done
    
    # Scalar remainder loop
    xorq %rcx, %rcx          # remainder counter
.remainder_loop:
    # Check if we've processed all remainder elements
    cmpq %rax, %rcx
    jge .remainder_done
    
    # Load scalar from A[i][vector_count + rcx]
    leaq (%rbx,%rcx), %rdx   # index = vector_count + rcx
    movsd (%r10,%rdx,8), %xmm2
    movsd (%r11,%rdx,8), %xmm3
    
    # Multiply and add to accumulator
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm4, %xmm4
    
    incq %rcx
    jmp .remainder_loop
    
.remainder_done:
    # Now xmm4[0] contains the sum
    
    # Compute address of C[i][j]
    movq %r8, %rax
    imulq %r12, %rax         # rax = i * n
    addq %r9, %rax           # rax = i*n + j
    leaq (%r14,%rax,8), %rdx # rdx = C + (i*n+j)*8
    
    # Load C[i][j]
    movsd (%rdx), %xmm5
    
    # beta * C[i][j]
    vmulsd %xmm11, %xmm5, %xmm5
    
    # alpha * sum
    vmulsd %xmm10, %xmm4, %xmm6
    
    # Add and store
    vaddsd %xmm6, %xmm5, %xmm5
    movsd %xmm5, (%rdx)
    
    # Increment j
    incq %r9
    jmp .column_loop
    
.next_row:
    # Increment i
    incq %r8
    jmp .row_loop
    
.done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    ret
