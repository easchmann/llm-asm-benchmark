.globl mm2
.type mm2, @function
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load pointers from stack (after 6 pushes = 48 bytes + return address = 56 offset)
    movq 56(%rsp), %r10      # B
    movq 64(%rsp), %r11      # C
    movq 72(%rsp), %r12      # D
    
    # Save dimensions in callee-saved registers
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl (from calling convention)
    movq %rdi, %r13          # r13 = ni
    movq %rsi, %r14          # r14 = nj
    movq %rdx, %r15          # r15 = nk
    movq %rcx, %rbx          # rbx = nl
    
    # Arguments in registers: r8=tmp, r9=A, r10=B, r11=C, r12=D
    # xmm0=alpha, xmm1=beta
    
    # ===== PART 1: tmp = alpha * A * B =====
    # For each i in [0, ni): for each j in [0, nj):
    #   tmp[i*nj + j] = alpha * sum_{k=0}^{nk} A[i*nk + k] * B[k*nj + j]
    
    xorq %rax, %rax          # i = 0
.L_loop_i_ab:
    cmpq %r13, %rax
    jge .L_part1_done
    
    xorq %rcx, %rcx          # j = 0
.L_loop_j_ab:
    cmpq %r14, %rcx
    jge .L_next_i_ab
    
    xorpd %xmm4, %xmm4       # accumulator = 0
    xorq %rdx, %rdx          # k = 0
.L_loop_k_ab:
    cmpq %r15, %rdx
    jge .L_store_tmp_ab
    
    # Load A[i*nk + k]
    movq %rax, %rsi
    imulq %r15, %rsi         # rsi = i * nk
    addq %rdx, %rsi          # rsi = i*nk + k
    movsd (%r9, %rsi, 8), %xmm2
    
    # Load B[k*nj + j]
    movq %rdx, %rsi
    imulq %r14, %rsi         # rsi = k * nj
    addq %rcx, %rsi          # rsi = k*nj + j
    movsd (%r10, %rsi, 8), %xmm3
    
    # Accumulate: xmm4 += alpha * A[i*nk+k] * B[k*nj+j]
    mulsd %xmm0, %xmm2       # xmm2 = alpha * A[i*nk+k]
    mulsd %xmm3, %xmm2       # xmm2 *= B[k*nj+j]
    addsd %xmm2, %xmm4       # xmm4 += xmm2
    
    incq %rdx
    jmp .L_loop_k_ab
    
.L_store_tmp_ab:
    # Store tmp[i*nj + j]
    movq %rax, %rsi
    imulq %r14, %rsi         # rsi = i * nj
    addq %rcx, %rsi          # rsi = i*nj + j
    movsd %xmm4, (%r8, %rsi, 8)
    
    incq %rcx
    jmp .L_loop_j_ab
    
.L_next_i_ab:
    incq %rax
    jmp .L_loop_i_ab
    
.L_part1_done:
    # ===== PART 2: D = tmp * C + beta * D =====
    # For each i in [0, ni): for each l in [0, nl):
    #   D[i*nl + l] = sum_{j=0}^{nj} tmp[i*nj + j] * C[j*nl + l] + beta * D[i*nl + l]
    
    xorq %rax, %rax          # i = 0
.L_loop_i_cd:
    cmpq %r13, %rax
    jge .L_part2_done
    
    xorq %rcx, %rcx          # l = 0
.L_loop_l_cd:
    cmpq %rbx, %rcx
    jge .L_next_i_cd
    
    xorpd %xmm4, %xmm4       # accumulator = 0
    xorq %rdx, %rdx          # j = 0
.L_loop_j_cd:
    cmpq %r14, %rdx
    jge .L_update_d_cd
    
    # Load tmp[i*nj + j]
    movq %rax, %rsi
    imulq %r14, %rsi         # rsi = i * nj
    addq %rdx, %rsi          # rsi = i*nj + j
    movsd (%r8, %rsi, 8), %xmm2
    
    # Load C[j*nl + l]
    movq %rdx, %rsi
    imulq %rbx, %rsi         # rsi = j * nl
    addq %rcx, %rsi          # rsi = j*nl + l
    movsd (%r11, %rsi, 8), %xmm3
    
    # Accumulate: xmm4 += tmp[i*nj+j] * C[j*nl+l]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm4
    
    incq %rdx
    jmp .L_loop_j_cd
    
.L_update_d_cd:
    # D[i*nl + l] = accumulator + beta * D[i*nl + l]
    movq %rax, %rsi
    imulq %rbx, %rsi         # rsi = i * nl
    addq %rcx, %rsi          # rsi = i*nl + l
    movsd (%r12, %rsi, 8), %xmm2
    
    mulsd %xmm1, %xmm2       # xmm2 = beta * D[i*nl+l]
    addsd %xmm2, %xmm4       # xmm4 += beta * D[i*nl+l]
    
    movsd %xmm4, (%r12, %rsi, 8)
    
    incq %rcx
    jmp .L_loop_l_cd
    
.L_next_i_cd:
    incq %rax
    jmp .L_loop_i_cd
    
.L_part2_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
