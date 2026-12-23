    .text
    .globl syrk
    .type syrk, @function

syrk:
    // Save callee-saved registers
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    // Reserve stack space for alpha and beta
    sub    $32, %rsp
    movsd  %xmm0, 0(%rsp)     // alpha
    movsd  %xmm1, 8(%rsp)     // beta

    // Move arguments to callee-saved registers
    mov    %rdi, %r12         // n
    mov    %rsi, %r13         // m
    mov    %r8,  %r14         // C base
    mov    %r9,  %r15         // A base

    // for i = 0; i < n; i++
    xor    %r10, %r10         // i = 0
.Lloop_i:
    cmp    %r12, %r10
    jge    .Lend_i

    // C_i = C + i*n*8
    mov    %r10, %rax
    imul   %r12, %rax         // i*n
    lea    (%r14,%rax,8), %rbx   // rbx = &C[i][0]

    // Scale the first i+1 elements of the row by beta
    xor    %r11, %r11         // j = 0
.Lloop_j_scale:
    cmp    %r10, %r11
    jg     .Lend_j_scale      // if j > i, exit

    movsd  (%rbx,%r11,8), %xmm2
    mulsd  8(%rsp), %xmm2     // * beta
    movsd  %xmm2, (%rbx,%r11,8)

    inc    %r11
    jmp    .Lloop_j_scale
.Lend_j_scale:

    // A_i = A + i*m*8
    mov    %r10, %rax
    imul   %r13, %rax         // i*m
    lea    (%r15,%rax,8), %rdx   // rdx = &A[i][0]

    // for k = 0; k < m; k++
    xor    %rbp, %rbp         // k = 0
.Lloop_k:
    cmp    %r13, %rbp
    jge    .Lend_k

    // alpha_val = alpha
    movsd  0(%rsp), %xmm4

    // a_ik = A[i][k]
    movsd  (%rdx,%rbp,8), %xmm5

    // for j = 0; j <= i; j++
    xor    %r11, %r11         // j = 0
.Lloop_j_update:
    cmp    %r10, %r11
    jg     .Lend_j_update     // if j > i, exit

    // Compute A[j][k] = *(A + j*m*8 + k*8)
    mov    %r11, %rax
    imul   %r13, %rax         // j*m
    lea    (%r15,%rax,8), %rcx   // rcx = &A[j][0]
    movsd  (%rcx,%rbp,8), %xmm6   // xmm6 = A[j][k]

    // C[i][j] += alpha * a_ik * A[j][k]
    mulsd  %xmm5, %xmm6       // a_ik * A[j][k]
    mulsd  %xmm4, %xmm6       // alpha * (a_ik * A[j][k])

    movsd  (%rbx,%r11,8), %xmm7
    addsd  %xmm6, %xmm7
    movsd  %xmm7, (%rbx,%r11,8)

    inc    %r11
    jmp    .Lloop_j_update
.Lend_j_update:

    inc    %rbp
    jmp    .Lloop_k
.Lend_k:

    inc    %r10
    jmp    .Lloop_i
.Lend_i:

    // Restore stack and registers
    add    $32, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size syrk, .-syrk
