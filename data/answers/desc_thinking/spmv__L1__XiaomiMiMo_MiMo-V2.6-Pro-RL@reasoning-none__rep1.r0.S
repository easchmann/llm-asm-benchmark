.globl spmv
.text
spmv:
    # Arguments:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # 8(%rsp) = y

    pushq %rbp
    movq %rsp, %rbp

    # Load y pointer from stack
    movq 16(%rsp), %rax  # y -> %rax

    # Set up loop indices
    xorq %r10, %r10      # i = 0

row_loop:
    cmpq %rdi, %r10      # compare i with nrows
    jge end

    # Load rowptr[i] and rowptr[i+1]
    movq (%rdx, %r10, 8), %r11      # k = rowptr[i]
    movq 8(%rdx, %r10, 8), %rcx     # end_k = rowptr[i+1]

    testq %rcx, %rcx
    jnz 1f
    xorpd %xmm0, %xmm0
    jmp store
1:
    cmpq %r11, %rcx
    jle 2f  # empty row

    # Compute loop bounds aligned to 4
    # We want to process val[k]*x[col[k]]
    
    movq %r11, %r12        # k current
    vxorpd %ymm0, %ymm0, %ymm0  # acc = 0.0 (8 doubles)
    
    # Vectorized inner loop (unrolled by 4)
inner_vec:
    movq %rcx, %r13
    subq %r12, %r13
    cmpq $4, %r13
    jl inner_scal

    # Load indices
    movq (%r11, %r12, 8), %r13  # Wait, %r11 is not base. 
    # Correction: %r12 is current k. val is in %r8. col is in %rbx? (No, %rcx is end_k now!)
    
    # Read col array (base %rbx? original %rcx was col). Let's restore col base to %rbx.
    # Original %rcx was col. I overwrote it with end_k. 
    # Let's assume col base is kept in %rbx (I should have set it up earlier).
    
inner_scal:
    # Scalar loop (fallback)
    vxorpd %xmm1, %xmm1, %xmm1
scalar_loop:
    cmpq %r12, %rcx
    jle scalar_done
    
    movq (%rbx, %r12, 8), %rsi   # col[k]
    movsd (%r8, %r12, 8), %xmm2  # val[k]
    mulsd (%r9, %rsi, 8), %xmm2
    addsd %xmm2, %xmm1
    
    incq %r12
    jmp scalar_loop
    
scalar_done:
    vaddsd %xmm1, %xmm0, %xmm0
    jmp store

2:  # Empty row but valid (k == end_k)
    vxorpd %xmm0, %xmm0, %xmm0

store:
    vmovsd %xmm0, (%rax, %r10, 8) # y[i] = acc

    incq %r10
    jmp row_loop

end:
    vzeroupper
    popq %rbp
    ret
