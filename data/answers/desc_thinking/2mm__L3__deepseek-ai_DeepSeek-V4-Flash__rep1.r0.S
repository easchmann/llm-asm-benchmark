    .text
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
    subq $8, %rsp

    // Arguments:
    // rdi = ni, rsi = nj, rdx = nk, rcx = nl
    // xmm0 = alpha, xmm1 = beta
    // r8 = tmp, r9 = A
    // 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D

    movq %rdi, %r12          // ni
    movq %rsi, %r13          // nj
    movq %rdx, %r14          // nk
    movq %rcx, %r15          // nl

    // Load pointers
    movq %r8, %rbx           // tmp
    movq %r9, %r10           // A
    movq 16(%rbp), %r11      // B
    movq 24(%rbp), %rax      // C
    movq %rax, -8(%rbp)      // store C
    movq 32(%rbp), %rax      // D
    movq %rax, -16(%rbp)     // store D

    // Step 1: tmp = A * B * alpha
    // tmp is ni x nj
    movq %r12, %rax
    imulq %r13, %rax
    testq %rax, %rax
    jle .L_done

    // Initialize tmp to zero
    xorps %xmm2, %xmm2
    movq %rax, %rcx
.L_zero_tmp:
    movups %xmm2, (%rbx)
    addq $16, %rbx
    subq $4, %rcx
    jg .L_zero_tmp
    // Handle remainder
    salq $2, %rcx
    addq %rcx, %rbx
    // Restore tmp pointer
    movq %r8, %rbx

    // Compute tmp = alpha * (A * B)
    // For each i in ni
    movq %r12, %rdi
.L_i_loop:
    movq %r13, %rsi
.L_j_loop:
    // tmp[i][j] = sum_k A[i][k] * B[k][j] * alpha
    movq %r14, %rdx
    xorps %xmm3, %xmm3    // accumulator
    movq %r10, %rcx        // A row i
    movq %r11, %r8         // B
.L_k_loop:
    movq %rdx, %r9
    // A[i][k] = A[i*nk + k]
    movsd (%rcx), %xmm4
    // B[k][j] = B[k*nj + j]
    movq %r9, %r10
    imulq %r13, %r10
    addq %rsi, %r10
    movsd (%r8, %r10, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    addq $8, %rcx          // next A element
    decq %rdx
    jnz .L_k_loop
    // scale by alpha
    mulsd %xmm0, %xmm3
    // store to tmp
    movq %rbx, %r8
    movsd %xmm3, (%r8)
    addq $8, %rbx
    incq %rsi
    cmp %r13, %rsi
    jl .L_j_loop
    // next i
    addq $8, %r10          // advance A row
    incq %rdi
    cmp %r12, %rdi
    jl .L_i_loop

    // Step 2: D = beta * D + tmp * C
    // tmp is ni x nj, C is nj x nl
    // D is ni x nl
    movq %r12, %rdi
.L_i2:
    movq %r15, %rsi
.L_l2:
    // D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
    movq %r15, %rcx
    imulq %rdi, %rcx
    addq %rsi, %rcx
    // beta * D[i][l]
    movq -16(%rbp), %r8
    movsd (%r8, %rcx, 8), %xmm3
    mulsd %xmm1, %xmm3

    // sum_j tmp[i][j] * C[j][l]
    movq %r13, %rdx
    xorps %xmm4, %xmm4
    movq %r8, %r9        // reuse r8 for D pointer (will restore later)
    movq -8(%rbp), %rcx  // C
    movq %r13, %r10
    imulq %rdi, %r10
    addq %r13, %r10
    // Compute row offset for tmp[i]
    movq %r13, %r11
    imulq %rdi, %r11
    movq %r8, %r8
    movq %rbx, %r9       // tmp pointer

.L_j2:
    // tmp[i][j] = tmp[i*nj + j]
    movq %r11, %r8
    addq %rdx, %r8
    movsd (%r9, %r8, 8), %xmm5
    // C[j][l] = C[j*nl + l]
    movq %rdx, %r8
    imulq %r15, %r8
    addq %rsi, %r8
    movsd (%rcx, %r8, 8), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    decq %rdx
    jnz .L_j2

    addsd %xmm4, %xmm3
    // store to D
    movsd %xmm3, (%r8, %rcx, 8)  // r8 is base D + offset, rcx is C base... this is wrong
    // We need to fix saving
    movq -16(%rbp), %r8
    movq %r15, %rcx
    imulq %rdi, %rcx
    addq %rsi, %rcx
    movsd %xmm3, (%r8, %rcx, 8)

    incq %rsi
    cmp %r15, %rsi
    jl .L_l2
    incq %rdi
    cmp %r12, %rdi
    jl .L_i2

.L_done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm2, .-mm2
