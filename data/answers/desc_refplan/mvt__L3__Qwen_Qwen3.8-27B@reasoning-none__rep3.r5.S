.text
.globl mvt
.type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    
    # Save registers we'll overwrite
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    # r8 = y_2, r9 = A
    
    # Compute 8*n for row stride
    leaq    (%r12, %r12, 4), %rax
    shll    $1, %eax
    movq    %rax, %r10      # r10 = 8*n (row stride in bytes)
    
    # Compute n & -4 for vector loop limit
    movq    %r12, %rax
    andq    $-4, %rax
    movq    %rax, %r11      # r11 = n & -4
    
    xorl    %ebx, %ebx      # rbx = i = 0 (row index)
    
.Lrow_loop:
    cmpq    %r12, %rbx
    jge     .Ldone
    
    # i = rbx
    # Compute base address of row i in A: A + i * 8*n
    movq    %r10, %rax
    imulq   %rbx, %rax
    leaq    (%r9, %rax), %rax    # %rax = pointer to start of row i in A
    
    # Save the row pointer
    movq    %rax, %r14_tmp  # Can't use r14_tmp, let's use another approach
    
    # Actually, let's use a different register for the row pointer
    # Let me reorganize: use r10 for row pointer temporarily
    
    # Broadcast y2[i] into a YMM register for the outer product part
    # y2 is in r8. Index is rbx.
    vmovsd  (%r8, %rbx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm3    # %ymm3 = [y2[i], y2[i], y2[i], y2[i]]
    
    # Accumulator for dot product (x1 update)
    vpxor   %ymm2, %ymm2, %ymm2  # %ymm2 = 0.0
    
    # Pointer to current element in row A
    movq    %rax, %rsi            # %rsi = current A pointer
    
    # Vector part of the inner loop: j from 0 to (n & -4)
    # We will process 4 doubles at a time.
    # Limit is r11 (n & -4). Start j = 0.
    xorl    %edx, %edx            # %rdx = j = 0 (element index)
    
.Lvec_loop:
    cmpq    %r11, %rdx
    jge     .Lvec_done
    
    # Load A[i, j..j+3]
    # rsi points to A[i,0]. We need A[i, j].
    # Address = rsi + j * 8
    vmovupd (%rsi, %rdx, 8), %ymm0   # %ymm0 = A[i, j..j+3]
    
    # Load y1[j..j+3]
    vmovupd (%r15, %rdx, 8), %ymm1   # %ymm1 = y1[j..j+3]
    
    # Dot product accumulation
    vmulpd  %ymm1, %ymm0, %ymm4      # %ymm4 = A[i, j..j+3] * y1[j..j+3]
    vaddpd  %ymm4, %ymm2, %ymm2      # %ymm2 += %ymm4
    
    # Outer product part: x2[j..j+3] += A[i, j..j+3] * y2[i]
    # %ymm3 holds y2[i] broadcast.
    vmulpd  %ymm3, %ymm0, %ymm4      # %ymm4 = A[i, j..j+3] * y2[i]
    vmovupd (%r14, %rdx, 8), %ymm5   # %ymm5 = x2[j..j+3]
    vaddpd  %ymm4, %ymm5, %ymm5      # %ymm5 += %ymm4
    vmovupd %ymm5, (%r14, %rdx, 8)   # store back to x2[j..j+3]
    
    addq    $4, %rdx                 # j += 4
    jmp     .Lvec_loop

.Lvec_done:
    # Handle scalar tail for dot product and outer product
    # j is currently at r11 (which is n & -4). We need to go up to n (r12).
    cmpq    %r12, %rdx
    je      .Lrow_dot_done
    
    # Tail dot product sum
    vxorpd  %xmm5, %xmm5, %xmm5      # Initialize tail sum to 0
    
.Lscalar_tail_loop:
    # Load A[i, j]
    vmovsd  (%rsi, %rdx, 8), %xmm0
    # Load y1[j]
    vmovsd  (%r15, %rdx, 8), %xmm1
    
    # Dot product: tail_sum += A[i,j] * y1[j]
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5
    
    # Outer product: x2[j] += A[i,j] * y2[i]
    # y2[i] is in ymm3. Let's get the scalar value.
    vmovsd  (%r8, %rbx, 8), %xmm2   # y2[i]
    vmulsd  %xmm2, %xmm0, %xmm2     # A[i,j] * y2[i]
    vaddsd  (%r14, %rdx, 8), %xmm2, %xmm2  # x2[j] + product
    vmovsd  %xmm2, (%r14, %rdx, 8)   # store
    
    addq    $1, %rdx
    cmpq    %r12, %rdx
    jl      .Lscalar_tail_loop
    
    # Add tail sum to ymm2 accumulator (add to lowest lane)
    vaddsd  %xmm5, %ymm2, %ymm2

.Lrow_dot_done:
    # Reduce ymm2 to a scalar sum
    vextractf128 $0, %ymm2, %xmm0   # %xmm0 = [a0, a1]
    vextractf128 $1, %ymm2, %xmm1   # %xmm1 = [a2, a3]
    vaddpd    %xmm1, %xmm0, %xmm0   # %xmm0 = [a0+a2, a1+a3]
    vpermilpd $0x5, %xmm0, %xmm1    # %xmm1 = [a1+a3, a0+a2]
    vaddsd    %xmm0, %xmm1, %xmm1   # %xmm1 = total sum
    
    # Update x1[i]
    vaddsd  (%r13, %rbx, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13, %rbx, 8)
    
    # Next row
    addq    $1, %rbx
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r10
    popq    %rbx
    ret

.size mvt, .-mvt
