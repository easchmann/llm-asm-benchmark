.globl mm2
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp
    
    # Load pointers from stack arguments
    # Arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl
    #            xmm0=alpha, xmm1=beta
    #            r8=tmp, r9=A
    #            [rbp+16]=B, [rbp+24]=C, [rbp+32]=D
    movq 16(%rbp), %r10  # B
    movq 24(%rbp), %r11  # C
    movq 32(%rbp), %r12  # D
    
    # Save alpha and beta in caller-saved registers
    movsd %xmm0, %xmm14    # alpha
    movsd %xmm1, %xmm15    # beta
    
    # Step 1: Compute tmp = alpha * A * B (ni x nj matrix)
    # For each i in [0, ni):
    #   For each j in [0, nj):
    #     tmp[i*nj + j] = alpha * sum(A[i*nk + k] * B[k*nj + j] for k in [0, nk))
    
    xorq %r13, %r13  # i = 0
.loop_i1:
    cmpq %rdi, %r13
    jge .step2_start
    
    xorq %r14, %r14  # j = 0
.loop_j1:
    cmpq %rsi, %r14
    jge .loop_i1_next
    
    pxor %xmm2, %xmm2  # accumulator = 0
    xorq %r15, %r15     # k = 0
.loop_k1:
    cmpq %rdx, %r15
    jge .k1_done
    
    # Load A[i*nk + k]
    movq %r13, %rax
    imulq %rdx, %rax
    addq %r15, %rax
    movsd (%r9,%rax,8), %xmm3
    
    # Load B[k*nj + j]
    movq %r15, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd (%r10,%rax,8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r15
    jmp .loop_k1
    
.k1_done:
    # tmp[i*nj + j] = alpha * accumulator
    mulsd %xmm14, %xmm2
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd %xmm2, (%r8,%rax,8)
    
    incq %r14
    jmp .loop_j1
    
.loop_i1_next:
    incq %r13
    jmp .loop_i1
    
.step2_start:
    # Step 2: Compute D = tmp * C + beta * D (ni x nl matrix)
    # For each i in [0, ni):
    #   For each l in [0, nl):
    #     D[i*nl + l] = beta * D[i*nl + l] + sum(tmp[i*nj + j] * C[j*nl + l] for j in [0, nj))
    
    xorq %r13, %r13  # i = 0
.loop_i2:
    cmpq %rdi, %r13
    jge .done
    
    xorq %r15, %r15  # l = 0
.loop_l:
    cmpq %rcx, %r15
    jge .loop_i2_next
    
    pxor %xmm2, %xmm2  # accumulator = 0
    xorq %r14, %r14     # j = 0
.loop_j2:
    cmpq %rsi, %r14
    jge .j2_done
    
    # Load tmp[i*nj + j]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd (%r8,%rax,8), %xmm3
    
    # Load C[j*nl + l]
    movq %r14, %rax
    imulq %rcx, %rax
    addq %r15, %rax
    movsd (%r11,%rax,8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r14
    jmp .loop_j2
    
.j2_done:
    # Load D[i*nl + l]
    movq %r13, %rax
    imulq %rcx, %rax
    addq %r15, %rax
    movsd (%r12,%rax,8), %xmm3
    
    # D[i*nl + l] = beta * D[i*nl + l] + accumulator
    mulsd %xmm15, %xmm3
    addsd %xmm3, %xmm2
    
    # Store result back to D[i*nl + l]
    movsd %xmm2, (%r12,%rax,8)
    
    incq %r15
    jmp .loop_l
    
.loop_i2_next:
    incq %r13
    jmp .loop_i2
    
.done:
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
