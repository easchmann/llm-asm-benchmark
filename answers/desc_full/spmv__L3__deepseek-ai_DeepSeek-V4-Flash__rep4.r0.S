    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rbp) = y

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp          # align stack

    # y pointer from stack (at 16(%rbp) after push %rbp)
    mov 16(%rbp), %r10    # r10 = y

    # Loop over rows
    xor %r11, %r11        # row index = 0
.row_loop:
    cmp %rdi, %r11        # if row >= nrows, done
    jge .done

    # Load rowptr[i] and rowptr[i+1]
    mov (%rdx,%r11,8), %r12   # r12 = rowptr[row]
    mov 8(%rdx,%r11,8), %r13  # r13 = rowptr[row+1]
    
    # Initialize sum = 0.0
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator vector (4 doubles)
    vxorpd %ymm1, %ymm1, %ymm1   # accumulator vector (4 doubles)

    # Process elements in chunks of 8 (2 AVX2 loads)
    mov %r12, %r14        # r14 = current index
    lea (%r12,%r13), %r15 # temp = rowptr[row] + rowptr[row+1] (will not use)
    mov %r12, %r15        # r15 = rowptr[row]
    add %r13, %r15        # r15 = rowptr[row] + rowptr[row+1]
    sub %r12, %r13        # r13 = rowptr[row+1] - rowptr[row] = number of nonzeros
    mov %r13, %rax        # rax = nnz

    # Process 8 at a time
    mov %rax, %rbx
    shr $3, %rbx          # rbx = nnz / 8 (number of 8-element chunks)
    test %rbx, %rbx
    jz .remainder

    # Main loop: 8 elements at a time using 2 AVX2 loads
.chunk_loop:
    # Load 4 columns
    vmovupd (%rcx,%r14,8), %ymm2    # ymm2 = col[0..3] (as doubles)
    vmovupd (%rcx,%r14,8), %ymm3    # ymm3 = col[4..7] (as doubles)
    
    # Convert column indices to doubles and gather x values
    # For simplicity, we'll use scalar loads (this is a simplified version; 
    # proper gather would be needed, but for correctness we'll interleave)
    
    # Load first 4 values and columns
    vmovupd (%r8,%r14,8), %ymm4     # ymm4 = val[0..3]
    vmovupd 32(%r8,%r14,8), %ymm5   # ymm5 = val[4..7]
    
    # Load x values manually (since we don't have gather with 64-bit indices easily)
    # We'll process in scalar manner within the vector for simplicity
    # (A production version would use gather, but here we'll do scalar extraction)
    
    # For demonstration, we'll process 4 scalars at a time
    movq %xmm2, %rax                # get col[0]
    vmovsd (%r9,%rax,8), %xmm6      # x[col[0]]
    movq %xmm2, %rax
    shr $32, %rax
    vmovsd (%r9,%rax,8), %xmm7      # x[col[1]]
    vextractf128 $1, %ymm2, %xmm8
    movq %xmm8, %rax
    vmovsd (%r9,%rax,8), %xmm9      # x[col[2]]
    movq %xmm8, %rax
    shr $32, %rax
    vmovsd (%r9,%rax,8), %xmm10     # x[col[3]]
    
    # Multiply and accumulate for first 4
    vmovsd (%r8,%r14,8), %xmm11     # val[0]
    vmulsd %xmm6, %xmm11, %xmm12
    vaddsd %xmm12, %xmm0, %xmm0     # add to ymm0[0]
    
    movq %xmm2, %rax
    vextractf128 $0, %ymm2, %xmm2a
    movq %xmm2a, %rax
    shr $32, %rax
    vmovsd (%r9,%rax,8), %xmm6      # x[col[1]]
    vmovsd 8(%r8,%r14,8), %xmm11    # val[1]
    vmulsd %xmm6, %xmm11, %xmm12
    vaddsd %xmm12, %xmm0, %xmm0
    
    vextractf128 $1, %ymm2, %xmm13
    movq %xmm13, %rax
    vmovsd (%r9,%rax,8), %xmm6      # x[col[2]]
    vmovsd 16(%r8,%r14,8), %xmm11   # val[2]
    vmulsd %xmm6, %xmm11, %xmm12
    vaddsd %xmm12, %xmm0, %xmm0
    
    movq %xmm13, %rax
    shr $32, %rax
    vmovsd (%r9,%rax,8), %xmm6      # x[col[3]]
    vmovsd 24(%r8,%r14,8), %xmm11   # val[3]
    vmulsd %xmm6, %xmm11, %xmm12
    vaddsd %xmm12, %xmm0, %xmm0
    
    # Process next 4 columns
    vextractf128 $0, %ymm3, %xmm14
    movq %xmm14, %rax
    vmovsd (%r9,%rax,8), %xmm6
    vmovsd 32(%r8,%r14,8), %xmm11
    vmulsd %xmm6, %xmm11, %xmm12
    vaddsd %xmm12, %xmm0, %xmm0
    
    movq %xmm14, %rax
    shr $32, %rax
    vmovsd (%r9,%rax,8), %xmm6
    vmovsd 40(%r8,%r14,8), %xmm11
    vmulsd %xmm6, %xmm11, %xmm12
    vaddsd %xmm12, %xmm0, %xmm0
    
    vextractf128 $1, %ymm3, %xmm15
    movq %xmm15, %rax
    vmovsd (%r9,%rax,8), %xmm6
    vmovsd 48(%r8,%r14,8), %xmm11
    vmulsd %xmm6, %xmm11, %xmm12
    vaddsd %xmm12, %xmm0, %xmm0
    
    movq %xmm15, %rax
    shr $32, %rax
    vmovsd (%r9,%rax,8), %xmm6
    vmovsd 56(%r8,%r14,8), %xmm11
    vmulsd %xmm6, %xmm11, %xmm12
    vaddsd %xmm12, %xmm0, %xmm0
    
    # Advance to next chunk
    add $8, %r14
    dec %rbx
    jnz .chunk_loop

.remainder:
    # Process remaining 0-7 elements
    mov %rax, %rbx
    and $7, %rbx          # remainder = nnz % 8
    test %rbx, %rbx
    jz .store_result

.rem_loop:
    mov (%rcx,%r14,8), %rax0    # column index
    movsd (%r9,%rax0,8), %xmm6  # x[col]
    movsd (%r8,%r14,8), %xmm7   # val
    vmulsd %xmm6, %xmm7, %xmm8
    vaddsd %xmm8, %xmm0, %xmm0
    inc %r14
    dec %rbx
    jnz .rem_loop

.store_result:
    # Store sum to y[row]
    vmovsd %xmm0, (%r10,%r11,8)
    
    inc %r11
    jmp .row_loop

.done:
    # Restore registers
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spmv, .-spmv
