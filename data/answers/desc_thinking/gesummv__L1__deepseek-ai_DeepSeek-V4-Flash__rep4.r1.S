    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Move arguments to callee-saved registers
    mov %rdi, %r12           # n
    mov %rcx, %r13           # A
    mov %r8, %r14            # B
    mov %r9, %r15            # tmp
    
    # Stack layout after pushes:
    # rsp+48: return address
    # rsp+56: original rbp
    # rsp+64: original rbx
    # rsp+72: original r12
    # rsp+80: original r13
    # rsp+88: original r14
    # rsp+96: original r15
    # rsp+104: x (7th argument, on stack at rsp+8 originally)
    # rsp+112: y (8th argument, on stack at rsp+16 originally)
    
    mov 104(%rsp), %r8     # x
    mov 112(%rsp), %r9     # y
    
    # Broadcast alpha and beta (in xmm0 and xmm1)
    vbroadcastsd %xmm0, %ymm14   # alpha
    vbroadcastsd %xmm1, %ymm15   # beta
    
    # Main loop over rows
    xor %r10, %r10              # i = 0
.Lrow_loop:
    cmp %r12, %r10
    jge .Ldone
    
    # Compute row offset: i * n
    mov %r10, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %r11     # A_row pointer
    lea (%r14,%rax,8), %rbx     # B_row pointer
    
    # Zero accumulators
    vxorpd %ymm0, %ymm0, %ymm0  # tmp_sum
    vxorpd %ymm1, %ymm1, %ymm1  # y_sum
    
    # Process columns in chunks of 4
    xor %rcx, %rcx              # j = 0
    mov %r12, %rax
    and $-4, %rax               # n_aligned = n & ~3
    jz .Lscalar_loop            # if n < 4
    
.Lvector_loop:
    # Load x[j..j+3]
    vmovupd (%r8,%rcx,8), %ymm2
    
    # A[i][j..j+3]
    vmovupd (%r11,%rcx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    
    # B[i][j..j+3]
    vmovupd (%rbx,%rcx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    
    add $4, %rcx
    cmp %rax, %rcx
    jl .Lvector_loop
    
.Lscalar_loop:
    cmp %r12, %rcx
    jge .Lvec_done
    
    # Scalar processing for remaining elements
    movsd (%r8,%rcx,8), %xmm2   # x[j]
    movsd (%r11,%rcx,8), %xmm3  # A[i][j]
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    
    movsd (%rbx,%rcx,8), %xmm4  # B[i][j]
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm1
    
    inc %rcx
    jmp .Lscalar_loop
    
.Lvec_done:
    # Horizontal sum of vector accumulators
    # For ymm0 (tmp_sum)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0   # tmp_sum in xmm0
    
    # For ymm1 (y_sum)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1   # y_sum in xmm1
    
    # Store tmp[i]
    movsd %xmm0, (%r15,%r10,8)
    
    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    # Use scalar versions since alpha/beta are scalar
    vmulsd %xmm14, %xmm0, %xmm0   # alpha * tmp[i]
    vmulsd %xmm15, %xmm1, %xmm1   # beta * y_sum
    vaddsd %xmm1, %xmm0, %xmm0    # final y[i]
    movsd %xmm0, (%r9,%r10,8)     # store y[i]
    
    inc %r10
    jmp .Lrow_loop
    
.Ldone:
    # Restore callee-saved registers (reverse order)
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size gesummv, .-gesummv
