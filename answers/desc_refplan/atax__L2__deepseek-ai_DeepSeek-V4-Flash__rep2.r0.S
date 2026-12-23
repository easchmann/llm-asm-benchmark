    .text
    .globl atax
    .type atax, @function

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    pushq %rbp              # save frame pointer (not strictly needed)
    movq %rsp, %rbp         # new frame (optional)
    
    # Step 1: clear y
    movq %rsi, %r10         # j = n
    movq %rsi, %r11
    andq $-4, %r11          # r11 = n & -4  (multiple of 4)
    
    xorl %r10d, %r10d       # j = 0
    cmpq %r11, %r10
    jge .clear_scalar
.vector_clear_loop:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r10,8)
    addq $4, %r10
    cmpq %r11, %r10
    jl .vector_clear_loop
    
.clear_scalar:
    cmpq %rsi, %r10
    jge .clear_done
.scalar_clear_loop:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%r10,8)
    incq %r10
    cmpq %rsi, %r10
    jl .scalar_clear_loop
.clear_done:

    # Prepare for row loop
    movq %rdi, %rax         # save m
    movq %r9, %r12          # tmp pointer save
    movq %r8, %r13          # y pointer save
    

.row_loop:
    # rdx = current row pointer
    # r9  = tmp[i] pointer
    # rdi = remaining rows
    
    # Dot product: s = sum A[i][j] * x[j]
    vxorpd %ymm4, %ymm4, %ymm4   # accumulator (0.0)
    xorl %r10d, %r10d
    cmpq %r11, %r10
    jge .dot_scalar
    
.dot_vector_loop:
    vmovupd (%rdx,%r10,8), %ymm0
    vmovupd (%rcx,%r10,8), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm4, %ymm4
    addq $4, %r10
    cmpq %r11, %r10
    jl .dot_vector_loop
    
    # Reduce ymm4 to scalar
    vextractf128 $1, %ymm4, %xmm0   # high 128 -> xmm0
    vaddpd %xmm0, %xmm4, %xmm4      # low+high
    vunpckhpd %xmm4, %xmm4, %xmm0
    vaddsd %xmm0, %xmm4, %xmm4      # now xmm4[0] = sum
    
.dot_scalar:
    cmpq %rsi, %r10
    jge .dot_done
.dot_scalar_loop:
    vmovsd (%rdx,%r10,8), %xmm0
    vmovsd (%rcx,%r10,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm4, %xmm4
    incq %r10
    cmpq %rsi, %r10
    jl .dot_scalar_loop
.dot_done:

    # Store s = tmp[i]
    vmovsd %xmm4, (%r9)

    # Update y: y[j] += A[i][j] * s
    # Broadcast s to ymm4
    vbroadcastsd (%r9), %ymm4
    xorl %r10d, %r10d
    cmpq %r11, %r10
    jge .update_scalar
    
.update_vector_loop:
    vmovupd (%rdx,%r10,8), %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    vmovupd (%r13,%r10,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r10,8)
    addq $4, %r10
    cmpq %r11, %r10
    jl .update_vector_loop
    
.update_scalar:
    cmpq %rsi, %r10
    jge .update_done
.update_scalar_loop:
    vmovsd (%rdx,%r10,8), %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    vmovsd (%r13,%r10,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%r10,8)
    incq %r10
    cmpq %rsi, %r10
    jl .update_scalar_loop
.update_done:

    # next row
    leaq (%rdx,%rsi,8), %rdx
    addq $8, %r9
    decq %rdi
    jnz .row_loop

    vzeroupper
    popq %rbp
    ret
.size atax, .-atax
