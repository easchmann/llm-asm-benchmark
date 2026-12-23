    .text
    .globl mm2
    .type mm2, @function

mm2:
    // Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    // Move arguments to callee-saved registers
    movq %rdi, %r12        // r12 = ni
    movq %rsi, %r13        // r13 = nj
    movq %rdx, %r14        // r14 = nk
    movq %rcx, %r15        // r15 = nl
    movq %r8,  %rbx        // rbx = tmp
    movq %r9,  %r10        // r10 = A
    movq 8(%rsp),  %r11    // r11 = B

    // Keep alpha and beta in xmm registers
    vmovapd %xmm0, %xmm15  // xmm15 = alpha
    vmovapd %xmm1, %xmm14  // xmm14 = beta

    // ==================================================================
    // Stage 1: tmp = alpha * (A * B)
    // ==================================================================
    xorl %eax, %eax            // i = 0
.L_stage1_i_loop:
    cmpq %r12, %rax
    jge .L_stage1_i_done

    // Compute row pointers
    movq %r10, %rdi            // rdi = A base
    imulq %r14, %rax, %rdx     // rdx = i * nk
    leaq (%rdi,%rdx,8), %rdi   // rdi = A[i][0]

    movq %rbx, %rdx            // rdx = tmp base
    imulq %r13, %rax, %rcx     // rcx = i * nj
    leaq (%rdx,%rcx,8), %rdx   // rdx = tmp[i][0]

    // Middle loop over j, vectorized 4 at a time
    xorl %esi, %esi            // j = 0
    movq %r13, %rcx
    subq $3, %rcx              // rcx = nj - 4 (last vector start)
    cmpq %rcx, %rsi
    jg .L_stage1_j_remainder

.L_stage1_j_vec:
    // Four accumulators: ymm0..ymm3 (or use one ymm for each of 4 columns)
    vxorpd %ymm0, %ymm0, %ymm0   // acc for columns j,j+1,j+2,j+3

    // Inner loop over k
    xorl %r9d, %r9d            // k = 0
.L_stage1_k_vec:
    // Load A[i][k] as scalar, broadcast to ymm
    vbroadcastsd (%rdi,%r9,8), %ymm1
    // Load 4 consecutive B elements: B[k][j..j+3]
    movq %r11, %rax
    imulq %r13, %r9, %rcx     // k * nj
    addq %rcx, %rax
    leaq (%rax,%rsi,8), %rax   // &B[k][j]
    vmovupd (%rax), %ymm2
    // FMA: acc += A_scalar * B_vec
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq %r9
    cmpq %r14, %r9
    jl .L_stage1_k_vec

    // Multiply accumulator by alpha and store to tmp[i][j..j+3]
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rsi,8)   // store to tmp[i][j..j+3]

    // Advance j by 4
    addq $4, %rsi
    movq %r13, %rcx
    subq $4, %rcx
    cmpq %rcx, %rsi
    jle .L_stage1_j_vec

.L_stage1_j_remainder:
    cmpq %r13, %rsi
    jge .L_stage1_i_next

.L_stage1_j_scalar:
    // Compute sum_k for this (i,j)
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %r9d, %r9d            // k = 0
.L_stage1_k_scalar:
    vmovsd (%rdi,%r9,8), %xmm1   // A[i][k]
    movq %r11, %rax
    imulq %r13, %r9, %rcx
    addq %rcx, %rax
    leaq (%rax,%rsi,8), %rax
    vmovsd (%rax), %xmm2        // B[k][j]
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r9
    cmpq %r14, %r9
    jl .L_stage1_k_scalar

    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rsi,8)  // tmp[i][j]

    incq %rsi
    cmpq %r13, %rsi
    jl .L_stage1_j_scalar

.L_stage1_i_next:
    incq %rax                   // i++
    jmp .L_stage1_i_loop

.L_stage1_i_done:
    // ==================================================================
    // Stage 2: D = beta * D + (tmp * C)
    // Uses stack at: 16(%rsp) = C, 24(%rsp) = D
    // ==================================================================
    xorl %eax, %eax            // i = 0
.L_stage2_i_loop:
    cmpq %r12, %rax
    jge .L_stage2_i_done

    // Row pointer of D: D + i*nl*8
    movq 24(%rsp), %rdi        // rdi = D base
    imulq %r15, %rax, %rdx     // rdx = i * nl
    leaq (%rdi,%rdx,8), %rdi   // rdi = D[i][0]

    // Row pointer of tmp: tmp + i*nj*8
    movq %rbx, %rdx
    imulq %r13, %rax, %rcx     // rcx = i * nj
    leaq (%rdx,%rcx,8), %rdx   // rdx = tmp[i][0]

    // Middle loop over l, vectorized 4 at a time
    xorl %esi, %esi            // l = 0
    movq %r15, %rcx
    subq $3, %rcx              // rcx = nl - 4
    cmpq %rcx, %rsi
    jg .L_stage2_l_remainder

.L_stage2_l_vec:
    // Load initial D[i][l..l+3], scale by beta
    vmovupd (%rdi,%rsi,8), %ymm0
    vmulpd %ymm14, %ymm0, %ymm0   // beta * D initial

    // Inner loop over j
    xorl %r9d, %r9d            // j = 0
.L_stage2_j_vec:
    // Load scalar tmp[i][j], broadcast
    vbroadcastsd (%rdx,%r9,8), %ymm1
    // Load C[j][l..l+3]
    movq 16(%rsp), %rax        // rax = C base
    imulq %r15, %r9, %rcx      // rcx = j * nl
    addq %rcx, %rax
    leaq (%rax,%rsi,8), %rax   // &C[j][l]
    vmovupd (%rax), %ymm2
    // accumulate: ymm0 += tmp * C
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq %r9
    cmpq %r13, %r9
    jl .L_stage2_j_vec

    // Store result to D
    vmovupd %ymm0, (%rdi,%rsi,8)
    addq $4, %rsi
    movq %r15, %rcx
    subq $4, %rcx
    cmpq %rcx, %rsi
    jle .L_stage2_l_vec

.L_stage2_l_remainder:
    cmpq %r15, %rsi
    jge .L_stage2_i_next

.L_stage2_l_scalar:
    // Load D[i][l] and scale by beta
    vmovsd (%rdi,%rsi,8), %xmm0
    vmulsd %xmm14, %xmm0, %xmm0

    // Inner loop over j
    xorl %r9d, %r9d
.L_stage2_j_scalar:
    vmovsd (%rdx,%r9,8), %xmm1   // tmp[i][j]
    movq 16(%rsp), %rax
    imulq %r15, %r9, %rcx
    addq %rcx, %rax
    leaq (%rax,%rsi,8), %rax
    vmovsd (%rax), %xmm2        // C[j][l]
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r9
    cmpq %r13, %r9
    jl .L_stage2_j_scalar

    vmovsd %xmm0, (%rdi,%rsi,8)
    incq %rsi
    cmpq %r15, %rsi
    jl .L_stage2_l_scalar

.L_stage2_i_next:
    incq %rax
    jmp .L_stage2_i_loop

.L_stage2_i_done:
    // Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size mm2, .-mm2
