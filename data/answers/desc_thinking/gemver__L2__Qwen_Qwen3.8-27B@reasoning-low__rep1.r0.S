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

    // Save alpha and beta
    movsd xmm0, -48(%rbp)
    movsd xmm1, -56(%rbp)

    // Map arguments to registers
    // rdi=n, rsi=A, rdx=u1, rcx=v1, r8=v2, r9=w
    // [rbp+8]=x, [rbp+16]=y, [rbp+24]=z
    mov %rdi, %r12      // r12 = n
    mov %rsi, %r13      // r13 = A
    mov %rdx, %r14      // r14 = u1
    mov %rcx, %r15      // r15 = v1
    mov %r8, %rax       // rax = v2
    mov %r9, %rbx       // rbx = w
    mov 8(%rbp), %rsi   // rsi = x
    mov 16(%rbp), %rdx  // rdx = y
    mov 24(%rbp), %rcx  // rcx = z

    // ================================================================
    // Step 1: A[i][j] += u1[i]*v1[j] + u1[i]*v2[j]  for all i, j
    // ================================================================
    mov $0, %r8               // i = 0
.s1_i:
    cmp %r12, %r8
    jge .s1_done

    // Broadcast u1[i] into ymm0
    movsd (%r14,%r8,8), %xmm0
    vpbroadcastq %xmm0, %ymm0

    // row_ptr = &A[i*n]
    mov %r8, %r10
    imul %r12, %r10
    lea (%r13,%r10,8), %r9

    // Inner loop: 4 columns at a time
    mov %r12, %r11
    and $-4, %r11             // r11 = n & ~3
    xor %r10, %r10            // j = 0
.s1_j:
    cmp %r11, %r10
    jge .s1_rem

    vmulpd %ymm0, (%r15,%r10,8), %ymm1
    vmulpd %ymm0, (%rax,%r10,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, (%r9,%r10,8), %ymm1
    vmovupd %ymm1, (%r9,%r10,8)

    add $4, %r10
    jmp .s1_j

.s1_rem:
    cmp %r12, %r10
    jge .s1_next_i
.s1_rem_loop:
    movsd (%r15,%r10,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rax,%r10,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    addsd %xmm1, (%r9,%r10,8)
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
    // Process columns in groups of 4
    mov %r12, %r8
    shr $2, %r8               // r8 = n>>2 (full column groups)
    xor %r10, %r10            // col_group = 0

.s2_groups:
    cmp %r8, %r10
    jge .s2_rem_cols

    // col_offset = col_group * 4
    lea (%r10,%r10,3), %r11

    vzeroaps %ymm0            // accumulator
    xor %r9, %r9              // j = 0
.s2_row:
    cmp %r12, %r9
    jge .s2_row_done

    // elem = j*n + col_offset
    mov %r9, %r10
    imul %r12, %r10
    add %r11, %r10

    // ymm1 = A[j*n+col_offset .. +3] * y[j]
    movsd (%rdx,%r9,8), %xmm2
    vpbroadcastq %xmm2, %ymm2
    vmulpd (%r13,%r10,8), %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    add $1, %r9
    jmp .s2_row

.s2_row_done:
    // ymm0 = A^T*y for columns [col_offset, col_offset+3]
    // x[col_offset..+3] += beta * ymm0 + z[col_offset..+3]
    movsd -56(%rbp), %xmm3
    vpbroadcastq %xmm3, %ymm3
    vmulpd %ymm0, %ymm3, %ymm1

    vmovupd (%rcx,%r11,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm1

    vmovupd (%rsi,%r11,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%r11,8)

    add $1, %r10
    jmp .s2_groups

.s2_rem_cols:
    // Handle remaining columns (n mod 4 of them)
    lea (%r8,%r8,3), %r11     // r11 = (n>>2)*4
    cmp %r12, %r11
    jge .s2_done

    mov %r11, %r9             // current column index
.s2_rem_col:
    cmp %r12, %r9
    jge .s2_done

    // Scalar dot product: t = sum_j A[j*n + r9] * y[j]
    vzeroaps %xmm0
    xor %r10, %r10            // j = 0
.s2_rem_dot:
    cmp %r12, %r10
    jge .s2_rem_dot_done

    mov %r10, %r14
    imul %r12, %r14
    add %r9, %r14

    movsd (%r13,%r14,8), %xmm1
    mulsd (%rdx,%r10,8), %xmm1
    addsd %xmm1, %xmm0

    add $1, %r10
    jmp .s2_rem_dot
.s2_rem_dot_done:
    // x[r9] += beta * t + z[r9]
    mulsd -56(%rbp), %xmm0
    addsd (%rcx,%r9,8), %xmm0
    addsd %xmm0, (%rsi,%r9,8)

    add $1, %r9
    jmp .s2_rem_col
.s2_done:

    // ================================================================
    // Step 3: w[i] += alpha * (A * x)[i]
    // (A * x)[i] = sum_j A[i*n + j] * x[j]
    // ================================================================
    mov $0, %r8               // i = 0
.s3_i:
    cmp %r12, %r8
    jge .s3_done

    // Row pointer: &A[i*n]
    mov %r8, %r10
    imul %r12, %r10
    lea (%r13,%r10,8), %r9

    // SIMD dot product of row i with x
    vzeroaps %ymm0
    mov %r12, %r11
    and $-4, %r11
    xor %r10, %r10            // j = 0
.s3_j:
    cmp %r11, %r10
    jge .s3_rem

    vmulpd (%r9,%r10,8), (%rsi,%r10,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    add $4, %r10
    jmp .s3_j

.s3_rem:
    cmp %r12, %r10
    jge .s3_hsum
    xorpd %xmm3               // scalar remainder accumulator
.s3_rem_loop:
    movsd (%r9,%r10,8), %xmm2
    mulsd (%rsi,%r10,8), %xmm2
    addsd %xmm2, %xmm3
    add $1, %r10
    cmp %r12, %r10
    jl .s3_rem_loop

.s3_hsum:
    // Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1
    haddpd %xmm0, %xmm0       // xmm0[0] = sum of all 4 lanes
    addsd %xmm3, %xmm0        // add remainder

    // w[i] += alpha * t
    mulsd -48(%rbp), %xmm0
    addsd %xmm0, (%rbx,%r8,8)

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
