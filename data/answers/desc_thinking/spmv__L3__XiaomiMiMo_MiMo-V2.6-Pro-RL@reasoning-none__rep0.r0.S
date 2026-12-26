.text
.globl spmv
.type spmv, @function

# Arguments:
#   rdi: long nrows
#   rsi: long ncols
#   rdx: const long *rowptr
#   rcx: const long *col
#   r8:  const double *val
#   r9:  const double *x
#   stack: double *y

spmv:
    # Load the y pointer from the stack (8 bytes above return address)
    movq 8(%rsp), %r11

    xorl %eax, %eax      # i = 0 (row index)

.Lrow_loop:
    cmpq %rdi, %rax
    jge .Ldone

    movq (%rdx,%rax,8), %r10       # r10 = rowptr[i]
    movq 8(%rdx,%rax,8), %r12      # r12 = rowptr[i+1]
    xorpd %xmm0, %xmm0             # sum = 0.0

    cmpq %r12, %r10
    jge .Lrow_done

    # r12 = end pointer
    leaq (%rcx,%r12,8), %r15       # r15 = &col[rowptr[i+1]] (end pointer for col)

    # Align col pointer to 32-byte boundary.
    # We will process 4 elements at a time using AVX2, requiring 32-byte alignment of the load address.
    # We start by processing scalar elements until alignment is achieved.
    leaq (%rcx,%r10,8), %r14       # r14 = current col pointer
    movq %r14, %r13
    andq $31, %r13
    jz .Lcol_aligned

    # Align: handle up to 3 scalar elements to reach 32-byte boundary
    # (Since 8 bytes per element, we need up to 3 elements to align).
.Lalign_loop:
    cmpq %r15, %r14
    jge .Lrow_done
    movq (%r14), %r12              # col idx
    movsd (%r8), %xmm1             # val
    movsd (%r9,%r12,8), %xmm2      # x[col_idx]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r14
    addq $8, %r8
    testq $31, %r14
    jnz .Lalign_loop

.Lcol_aligned:
    # Main AVX2 vectorized loop.
    # End pointer for vector loop: r15 - 32 (since we advance by 32 bytes per step)
    # But we must check against r15 in the loop condition.
    leaq -32(%r15), %r12           # r12 = limit for vector loop (pointer)
    
.Lvec_loop:
    cmpq %r12, %r14
    ja .Lscalar_loop               # If r14 > r12, we have < 4 elements left

    vmovdqu (%r14), %ymm4          # ymm4 = indices [i0, i1, i2, i3] (64-bit each)
    vmovupd (%r8), %ymm1           # ymm1 = vals

    # Gather x[col[i0..i3]]
    # Indices are in ymm4.
    vpxor %ymm5, %ymm5, %ymm5      # accumulator for gathered x
    
    # Use scalar extraction for each index to avoid scatter/gather complexity and ensure compatibility
    # But requirement asks for AVX2. We can use `vpgatherqd` or simulate.
    # Actually, `vpgatherdd` gathers 32-bit. `vpgatherdq` gathers doubles using 32-bit indices.
    # Indices are `long` (64-bit). `vpgatherqq` does not exist.
    # So we must gather using 64-bit indices manually or scalar inside the loop.
    
    # Let's process 4 elements using scalar extraction but vectorized mul/add, 
    # or just stay scalar if we can't use VPGATHERQQ (which doesn't exist).
    # However, we can extract 64-bit indices and use them.
    
    vpextrq $0, %xmm4, %r12
    movsd (%r9,%r12,8), %xmm5      # x0
    vpextrq $1, %xmm4, %r12
    movsd (%r9,%r12,8), %xmm6      # x1
    vpunpcklqdq %xmm6, %xmm5, %xmm5 # x0, x1
    vextracti128 $1, %ymm4, %xmm7
    vpextrq $0, %xmm7, %r12
    movsd (%r9,%r12,8), %xmm6      # x2
    vpextrq $1, %xmm7, %r12
    movsd (%r9,%r12,8), %xmm7      # x3
    vpunpcklqdq %xmm7, %xmm6, %xmm6 # x2, x3
    vinserti128 $1, %xmm6, %ymm5, %ymm5 # ymm5 = x0, x1, x2, x3

    vmulpd %ymm1, %ymm5, %ymm1     # ymm1 = val * x
    vaddpd %ymm1, %ymm0, %ymm0     # sum += val * x
    vaddpd %ymm1, %ymm1, %ymm1     # dummy to satisfy dependency chains if needed (not needed)
    
    # Actually strict accumulation is better done in the vector sum only.
    
    addq $32, %r14
    addq $32, %r8
    jmp .Lvec_loop

.Lscalar_loop:
    cmpq %r15, %r14
    jge .Lrow_done
    
    movq (%r14), %r12              # col idx
    movsd (%r8), %xmm1             # val
    mulsd (%r9,%r12,8), %xmm1      # val * x[col_idx]
    addsd %xmm1, %xmm0
    addq $8, %r14
    addq $8, %r8
    jmp .Lscalar_loop

.Lrow_done:
    # Horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = [a0+a2, a1+a3]
    movhlps %xmm0, %xmm1           # xmm1 = [a1+a3, 0]
    addsd %xmm1, %xmm0             # xmm0 = a0+a1+a2+a3
    
    movsd %xmm0, (%r11,%rax,8)     # y[i] = sum
    incq %rax
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size spmv, .-spmv
.section .note.GNU-stack,"",@progbits
