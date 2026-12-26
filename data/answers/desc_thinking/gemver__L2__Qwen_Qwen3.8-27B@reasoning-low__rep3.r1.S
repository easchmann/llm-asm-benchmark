    .text
    .globl gemver
    .type gemver, @function
    .size gemver, .-gemver

gemver:
    push   rbp
    mov    rbp, rsp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    sub    rsp, 64

    // Save arguments
    // rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    // [rbp+16]=w, [rbp+24]=x, [rbp+32]=y, [rbp+40]=z
    mov    [rbp-8],   rdi
    movsd  [rbp-16],  xmm0
    movsd  [rbp-24],  xmm1
    mov    [rbp-40],  rsi
    mov    [rbp-48],  rdx
    mov    [rbp-56],  rcx
    mov    [rbp-64],  r8
    mov    [rbp-72],  r9
    mov    [rbp-80],  [rbp+16]
    mov    [rbp-88],  [rbp+24]
    mov    [rbp-96],  [rbp+32]
    mov    [rbp-104], [rbp+40]

    // ==================== STEP 1 ====================
    // A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    mov    rbx,  [rbp-8]
    mov    r12,  [rbp-40]
    mov    r13,  [rbp-48]
    mov    r14,  [rbp-56]
    mov    r15,  [rbp-64]
    mov    r11,  [rbp-72]

    mov    r10, rbx
    shl    r10, 3

    lea    rax, [r12]
    xor    rdi, rdi
.s1_outer:
    cmp    rdi, rbx
    jge    .s1_done
    movsd  xmm4, [r13 + rdi*8]
    movsd  xmm5, [r15 + rdi*8]

    mov    rsi, r14
    mov    rdx, r11
    mov    rcx, rax
    mov    r8,  rbx
    xor    r9, r9
.s1_inner:
    cmp    r9, r8
    jge    .s1_next
    movsd  xmm0, [rsi]
    mulsd  xmm0, xmm4
    movsd  xmm1, [rdx]
    mulsd  xmm1, xmm5
    addsd  xmm0, xmm1
    addsd  [rcx], xmm0
    add    rsi, 8
    add    rdx, 8
    add    rcx, 8
    inc    r9
    jmp    .s1_inner
.s1_next:
    add    rax, r10
    inc    rdi
    jmp    .s1_outer
.s1_done:

    // ==================== STEP 2 ====================
    // x[i] += beta * (sum_j A[j][i]*y[j]) + z[i]
    mov    rbx,  [rbp-8]
    mov    r12,  [rbp-40]
    mov    r13,  [rbp-88]
    mov    r14,  [rbp-96]
    mov    r15,  [rbp-104]
    movsd  xmm5, [rbp-24]

    mov    r10, rbx
    shl    r10, 3

    xor    rdi, rdi
.s2_outer:
    cmp    rdi, rbx
    jge    .s2_done

    xorpd  xmm0, xmm0
    lea    rax, [r12 + rdi*8]
    mov    rsi, r14
    mov    r8,  rbx
    xor    r9, r9
.s2_inner:
    cmp    r9, r8
    jge    .s2_acc
    movsd  xmm1, [rax]
    mulsd  xmm1, [rsi]
    addsd  xmm0, xmm1
    add    rax, r10
    add    rsi, 8
    inc    r9
    jmp    .s2_inner
.s2_acc:
    mulsd  xmm0, xmm5
    addsd  xmm0, [r15 + rdi*8]
    addsd  [r13 + rdi*8], xmm0

    inc    rdi
    jmp    .s2_outer
.s2_done:

    // ==================== STEP 3 ====================
    // w[i] += alpha * (sum_j A[i][j]*x[j])
    mov    rbx,  [rbp-8]
    mov    r12,  [rbp-40]
    mov    r13,  [rbp-88]
    mov    r14,  [rbp-80]
    movsd  xmm5, [rbp-16]

    mov    r10, rbx
    shl    r10, 3

    lea    rax, [r12]
    xor    rdi, rdi
.s3_outer:
    cmp    rdi, rbx
    jge    .s3_done

    xorpd  xmm0, xmm0
    mov    rsi, rax
    mov    rdx, r13
    mov    r8,  rbx
    xor    r9, r9
.s3_inner:
    cmp    r9, r8
    jge    .s3_acc
    movsd  xmm1, [rsi]
    mulsd  xmm1, [rdx]
    addsd  xmm0, xmm1
    add    rsi, 8
    add    rdx, 8
    inc    r9
    jmp    .s3_inner
.s3_acc:
    mulsd  xmm0, xmm5
    addsd  [r14 + rdi*8], xmm0

    add    rax, r10
    inc    rdi
    jmp    .s3_outer
.s3_done:

    // Epilogue
    add    rsp, 64
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret
