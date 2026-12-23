    .text
    .globl trmm
    .type trmm, @function

// void trmm(long m, long n, double alpha, const double *A, double *B)
// rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp           // align stack

    mov     %rdi, %r15         // m
    mov     %rsi, %r14         // n
    mov     %rdx, %r13         // A
    mov     %rcx, %r12         // B

    // Broadcast alpha to all elements of a YMM register
    vbroadcastsd %xmm0, %ymm0
    vmovapd %ymm0, %ymm15      // save alpha in ymm15

    // For each column j of B (n columns)
    xor     %eax, %eax         // j = 0
.Lcolumn_loop:
    cmp     %r14, %rax
    jge     .Ldone

    // For each row i of B (m rows)
    xor     %ebx, %ebx         // i = 0
.Lrow_loop:
    cmp     %r15, %rbx
    jge     .Lnext_column

    // Compute result[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
    
    // First get B[i][j] into xmm1
    mov     %rbx, %r8
    imul    %r14, %r8          // i*n
    add     %rax, %r8          // i*n + j
    lea     (%r12,%r8,8), %r9  // &B[i][j]
    vmovsd  (%r9), %xmm1       // B[i][j]

    // Now loop over k from i+1 to m-1
    lea     1(%rbx), %rcx      // k = i+1
    cmp     %r15, %rcx         // if k >= m, skip inner loop
    jge     .Lstore_result

.Linner_loop:
    // Load A[k][i] - row k, column i
    mov     %rcx, %r8
    imul    %r15, %r8          // k*m
    add     %rbx, %r8          // k*m + i
    lea     (%r13,%r8,8), %r9  // &A[k][i]
    vmovsd  (%r9), %xmm2       // A[k][i]

    // Load B[k][j] - row k, column j
    mov     %rcx, %r8
    imul    %r14, %r8          // k*n
    add     %rax, %r8          // k*n + j
    lea     (%r12,%r8,8), %r9  // &B[k][j]
    vmovsd  (%r9), %xmm3       // B[k][j]

    // Multiply and accumulate
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    inc     %rcx
    cmp     %r15, %rcx         // k < m ?
    jl      .Linner_loop

.Lstore_result:
    // Multiply sum by alpha
    vmulsd  %xmm0, %xmm1, %xmm1

    // Store result to B[i][j]
    mov     %rbx, %r8
    imul    %r14, %r8          // i*n
    add     %rax, %r8          // i*n + j
    lea     (%r12,%r8,8), %r9  // &B[i][j]
    vmovsd  %xmm1, (%r9)

    inc     %rbx               // i++
    jmp     .Lrow_loop

.Lnext_column:
    inc     %rax               // j++
    jmp     .Lcolumn_loop

.Ldone:
    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size trmm, .-trmm
