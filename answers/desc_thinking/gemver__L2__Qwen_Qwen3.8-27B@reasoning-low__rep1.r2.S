.text
.global gemver
.type gemver, @function

gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp

    // Save alpha and beta on stack
    movsd %xmm0, -48(%rbp)    // alpha
    movsd %xmm1, -56(%rbp)    // beta

    // Map arguments to registers
    // System V: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    // Stack: [rbp+8]=w, [rbp+16]=x, [rbp+24]=y, [rbp+32]=z
    mov %rdi, %r12             // r12 = n
    mov %rsi, %r13             // r13 = A
    mov %rdx, %r14             // r14 = u1
    mov %rcx, %r15             // r15 = v1
    mov %r8, %rbx              // rbx = u2
    mov %r9, %rax              // rax = v2
    mov 8(%rbp), %rcx         // rcx = w
    mov 16(%rbp), %rdx        // rdx = x
    mov 24(%rbp), %rsi        // rsi = y
    mov 32(%rbp), %rdi        // rdi = z

    // ================================================================
    // Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    // ================================================================
    xor %r8, %r8                // i = 0
.s1_i:
    cmp %r12, %r8
    jge .s1_done

    // Broadcast u1[i] into ymm0
    movsd (%r14, %r8, 8), %xmm0
    vpbroadcastq %xmm0, %ymm0

    // Broadcast u2[i] into ymm1
    movsd (%rbx, %r8, 8), %xmm1
    vpbroadcastq %xmm1, %ymm1

    // row_ptr = &A[i*n]
    mov %r8, %r10
    imul %r12, %r10
    lea (%r13, %r10, 8), %r11

    // Inner loop: 4 columns at a time
    mov %r12, %r9
    and $-4, %r9                // r9 = n & ~3
    xor %r10, %r10              // j = 0
.s1_vec:
    cmp %r9, %r10
    jge .s1_rem

    vmulpd (%r15, %r10, 8), %ymm0, %ymm2
    vmulpd (%rax, %r10, 8), %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd (%r11, %r10, 8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11, %r10, 8)

    add $4, %r10
    jmp .s1_vec

.s1_rem:
    cmp %r12, %r10
    jge .s1_next_i
.s1_rem_loop:
    movsd (%r15, %r10, 8), %xmm2
    mulsd %xmm0, %xmm2
    movsd (%rax, %r10, 8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    addsd (%r11, %r10, 8), %xmm2
    movsd %xmm2, (%r11, %r10, 8)
    add $1, %r10
    cmp %r12, %r10
    jl .s1_rem_loop

.s1_next_i:
    add $1, %r8
    jmp .s1_i
.s1_done:

    // ================================================================
    // Step 2: x[i] += beta * (A^T * y)[i] + z[i]
    // (A^T * y)[i] = sum_j A[j*n + i] * y[j]
    // ================================================================
    mov %r12, %r8
    shr $2, %r8                 // r8 = n/4 (full column groups)
    xor %r10, %r10              // col_group = 0

.s2_groups:
    cmp %r8, %r10
    jge .s2_rem_cols

    // col_offset = col_group * 4
    lea (%r10, %r10, 2), %r11   // r11 = r10 * 3
    add %r10, %r11               // r11 = r10 * 4

    vxorpd %ymm0, %ymm0, %ymm0  // accumulator = 0
    xor %r9, %r9                 // j = 0
.s2_row:
    cmp %r12, %r9
    jge .s2_row_done

    // elem = j*n + col_offset (use rax as temp to preserve r10)
    mov %r9, %rax
    imul %r12, %rax
    add %r11, %rax

    movsd (%rsi, %r9, 8), %xmm1
    vpbroadcastq %xmm1, %ymm1
    vmulpd (%r13, %rax, 8), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    add $1, %r9
    jmp .s2_row

.s2_row_done:
    // x[col_offset..+3] += beta * ymm0 + z[col_offset..+3]
    movsd -56(%rbp), %xmm3
    vpbroadcastq %xmm3, %ymm3
    vmulpd %ymm0, %ymm3, %ymm1

    vmovupd (%rdi, %r11, 8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm1

    vmovupd (%rdx, %r11, 8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx, %r11, 8)

    add $1, %r10
    jmp .s2_groups

.s2_rem_cols:
    // Handle remaining columns (n mod 4 of them)
    lea (%r8, %r8, 2), %r11     // r11 = r8 * 3
    add %r8, %r11                // r11 = r8 * 4
    cmp %r12, %r11
    jge .s2_done

    mov %r11, %r9                // current column
.s2_rem_col:
    cmp %r12, %r9
    jge .s2_done

    // Scalar dot product: t = sum_j A[j*n + r9] * y[j]
    vxorpd %xmm0, %xmm0, %xmm0
    xor %r10, %r10               // j = 0
.s2_rem_dot:
    cmp %r12, %r10
    jge .s2_rem_dot_done

    mov %r10, %rax
    imul %r12, %rax
    add %r9, %rax                // rax = j*n + col

    movsd (%r13, %rax, 8), %xmm1
    mulsd (%rsi, %r10, 8), %xmm1
    addsd %xmm1, %xmm0

    add $1, %r10
    jmp .s2_rem_dot
.s2_rem_dot_done:
    // x[r9] += beta * t + z[r9]
    mulsd -56(%rbp), %xmm0
    addsd (%rdi, %r9, 8), %xmm0
    movsd (%rdx, %r9, 8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rdx, %r9, 8)

    add $1, %r9
    jmp .s2_rem_col
.s2_done:

    // ================================================================
    // Step 3: w[i] += alpha * (A * x)[i]
    // (A * x)[i] = sum_j A[i*n + j] * x[j]
    // ================================================================
    xor %r8, %r8                  // i = 0
.s3_i:
    cmp %r12, %r8
    jge .s3_done

    // Row pointer: &A[i*n]
    mov %r8, %r10
    imul %r12, %r10
    lea (%r13, %r10, 8), %r11

    // SIMD dot product of row i with x
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r12, %r9
    and $-4, %r9                  // r9 = n & ~3
    xor %r10, %r10                // j = 0
.s3_vec:
    cmp %r9, %r10
    jge .s3_rem

    vmovupd (%r11, %r10, 8), %ymm1
    vmulpd (%rdx, %r10, 8), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    add $4, %r10
    jmp .s3_vec

.s3_rem:
    cmp %r12, %r10
    jge .s3_hsum
    vxorpd %xmm3, %xmm3, %xmm3
.s3_rem_loop:
    movsd (%r11, %r10, 8), %xmm2
    mulsd (%rdx, %r10, 8), %xmm2
    addsd %xmm2, %xmm3
    add $1, %r10
    cmp %r12, %r10
    jl .s3_rem_loop

.s3_hsum:
    // Horizontal sum of ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    shufpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addsd %xmm3, %xmm0

    // w[i] += alpha * sum
    mulsd -48(%rbp), %xmm0
    movsd (%rcx, %r8, 8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rcx, %r8, 8)

    add $1, %r8
    jmp .s3_i
.s3_done:

    // Epilogue
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gemver, .-gemver
