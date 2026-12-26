.text
.global gemver
.type gemver, @function

gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r10
    push %r11
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp

    // Stack layout:
    // [rbp+8]  = w, [rbp+16] = x, [rbp+24] = y, [rbp+32] = z
    // [rbp-64] = alpha, [rbp-72] = beta
    // rsp = rbp - 80

    movsd %xmm0, -64(%rbp)
    movsd %xmm1, -72(%rbp)

    // Step 1 pointers
    mov %rdi, %r12             // n
    mov %rsi, %r13             // A
    mov %rdx, %r14             // u1
    mov %rcx, %r15             // v1
    mov %r8, %rbx              // u2
    mov %r9, %r10              // v2

    // ============================================
    // Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    // Temps: r8, r9, rax, r11, rcx, rsi, rdi
    // ============================================
    xor %r8, %r8
.s1_loop:
    cmp %r12, %r8
    jge .s1_end

    movsd (%r14, %r8, 8), %xmm0
    vpbroadcastq %xmm0, %ymm0
    movsd (%rbx, %r8, 8), %xmm1
    vpbroadcastq %xmm1, %ymm1

    mov %r8, %rax
    imul %r12, %rax
    lea (%r13, %rax, 8), %r9

    mov %r12, %r11
    and $-4, %r11

    xor %rax, %rax
.s1_vec:
    cmp %r11, %rax
    jge .s1_rem
    vmulpd (%r15, %rax, 8), %ymm0, %ymm2
    vmulpd (%r10, %rax, 8), %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd (%r9, %rax, 8), %ymm2, %ymm2
    vmovupd %ymm2, (%r9, %rax, 8)
    add $4, %rax
    jmp .s1_vec

.s1_rem:
    cmp %r12, %rax
    jge .s1_next_i
.s1_rem_loop:
    movsd (%r15, %rax, 8), %xmm2
    mulsd %xmm0, %xmm2
    movsd (%r10, %rax, 8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    addsd (%r9, %rax, 8), %xmm2
    movsd %xmm2, (%r9, %rax, 8)
    add $1, %rax
    cmp %r12, %rax
    jl .s1_rem_loop

.s1_next_i:
    add $1, %r8
    jmp .s1_loop
.s1_end:

    // ============================================
    // Step 2: x[i] += beta * (A^T*y)[i] + z[i]
    // (A^T*y)[i] = sum_j A[j*n+i]*y[j]
    // Temps: r8, r9, rax, r10, r11, rbx, r14, r15
    // ============================================
    mov 16(%rbp), %rcx
    mov 24(%rbp), %rsi
    mov 32(%rbp), %rdi

    mov %r12, %r8
    shr $2, %r8
    xor %r9, %r9
.s2_groups:
    cmp %r8, %r9
    jge .s2_rem_cols

    lea (%r9, %r9, 2), %rax
    add %r9, %rax

    vxorpd %ymm0, %ymm0, %ymm0
    xor %r10, %r10
.s2_rows:
    cmp %r12, %r10
    jge .s2_row_done

    mov %r10, %r11
    imul %r12, %r11
    add %rax, %r11
    lea (%r13, %r11, 8), %r11

    movsd (%rsi, %r10, 8), %xmm1
    vpbroadcastq %xmm1, %ymm1
    vmulpd (%r11, 0), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    add $1, %r10
    jmp .s2_rows

.s2_row_done:
    movsd -72(%rbp), %xmm3
    vpbroadcastq %xmm3, %ymm3
    vmulpd %ymm0, %ymm3, %ymm1

    vmovupd (%rdi, %rax, 8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm1

    vmovupd (%rcx, %rax, 8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx, %rax, 8)

    add $1, %r9
    jmp .s2_groups

.s2_rem_cols:
    lea (%r8, %r8, 2), %r9
    add %r8, %r9
    cmp %r12, %r9
    jge .s2_end

.s2_rem_col:
    cmp %r12, %r9
    jge .s2_end

    vxorpd %xmm0, %xmm0, %xmm0
    xor %r10, %r10
.s2_rem_dot:
    cmp %r12, %r10
    jge .s2_rem_dot_done
    mov %r10, %r11
    imul %r12, %r11
    add %r9, %r11
    movsd (%r13, %r11, 8), %xmm1
    mulsd (%rsi, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    add $1, %r10
    jmp .s2_rem_dot

.s2_rem_dot_done:
    mulsd -72(%rbp), %xmm0
    addsd (%rdi, %r9, 8), %xmm0
    movsd (%rcx, %r9, 8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rcx, %r9, 8)

    add $1, %r9
    jmp .s2_rem_col
.s2_end:

    // ============================================
    // Step 3: w[i] += alpha * (A*x)[i]
    // (A*x)[i] = sum_j A[i*n+j]*x[j]
    // Temps: r8, r9, rax, r10, rbx, r14, r15, rsi, rdi
    // ============================================
    mov 8(%rbp), %r11

    xor %r8, %r8
.s3_loop:
    cmp %r12, %r8
    jge .s3_end

    mov %r8, %rax
    imul %r12, %rax
    lea (%r13, %rax, 8), %r9

    vxorpd %ymm0, %ymm0, %ymm0
    mov %r12, %rbx
    and $-4, %rbx
    xor %rax, %rax
.s3_vec:
    cmp %rbx, %rax
    jge .s3_rem
    vmovupd (%r9, %rax, 8), %ymm1
    vmulpd (%rcx, %rax, 8), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rax
    jmp .s3_vec

.s3_rem:
    vxorpd %xmm3, %xmm3, %xmm3
    cmp %r12, %rax
    jge .s3_hsum
.s3_rem_loop:
    movsd (%r9, %rax, 8), %xmm1
    mulsd (%rcx, %rax, 8), %xmm1
    addsd %xmm1, %xmm3
    add $1, %rax
    cmp %r12, %rax
    jl .s3_rem_loop

.s3_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    movhlps %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addsd %xmm3, %xmm0

    mulsd -64(%rbp), %xmm0
    movsd (%r11, %r8, 8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11, %r8, 8)

    add $1, %r8
    jmp .s3_loop
.s3_end:

    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %rbx
    pop %rbp
    ret

.size gemver, .-gemver
