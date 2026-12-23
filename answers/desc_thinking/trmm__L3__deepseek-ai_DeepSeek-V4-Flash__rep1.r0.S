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

    // Compute transpose multiply: B^T = alpha * A^T * B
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

    // Compute B[i][j] = alpha * sum_{k=0}^{i} A[k][i] * B[k][j]
    // Since A is lower unit triangular, A[k][i] = 0 for k>i,
    // and A[i][i] = 1 (so not needed in sum, but we handle it separately)

    // Initialize accumulator with alpha * B[i][j] (since A[i][i]=1)
    lea     (%r12,%rbx,8), %r10     // &B[i][0]
    imul    %r14, %rbx
    lea     (%r12,%rbx,8), %r11     // &B[i][j] after imul
    // Actually, need to fix: we destroyed rbx in imul, so recompute
    mov     %rbx, %rcx              // save i
    imul    %r14, %rcx
    lea     (%r12,%rcx,8), %r11     // &B[i][j]
    mov     %rcx, %rbx              // restore i in rbx

    // Load B[i][j]
    vmovsd  (%r11), %xmm1
    vbroadcastsd %xmm1, %ymm1       // coefficient for i=j term: alpha*B[i][j]

    // Process k from 0 to i-1: A[k][i] * B[k][j]
    xor     %ecx, %ecx              // k = 0
    lea     (%r13,%rbx,8), %rdx     // row i of A (but we need columns, so adjust)
    // Actually A is m x m, row-major: A[k][i] = A[k*m + i]
    // We'll iterate k and load A[k][i] + B[k* n + j]

.Linner_loop:
    cmp     %rbx, %rcx              // k < i ?
    jge     .Lstore_result

    // Load B[k][j]
    mov     %rcx, %r8
    imul    %r14, %r8
    add     %r14, %r8               // k*n + j
    lea     (%r12,%r8,8), %r9
    vmovsd  (%r9), %xmm2
    vbroadcastsd %xmm2, %ymm2

    // Load A[k][i]  (A is m x m, row-major: A[k*m + i])
    mov     %rcx, %r8
    imul    %r15, %r8               // k*m
    add     %r8, %rbx               // k*m + i (but rbx is i, careful)
    // Oops, we destroyed rbx. Use different registers:
    // Let's redo properly.

    // Fix: use rdi for k*m+i calculation, but rdi is m. Use r8, r9, r10, r11
    mov     %rcx, %r8
    imul    %r15, %r8               // k*m
    add     %rbx, %r8               // k*m + i
    lea     (%r13,%r8,8), %r9
    vmovsd  (%r9), %xmm3
    vbroadcastsd %xmm3, %ymm3

    // Multiply and accumulate
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm1, %ymm4, %ymm1

    inc     %rcx
    jmp     .Linner_loop

.Lstore_result:
    // Scale the whole sum by alpha (we already included alpha in the i=j term, 
    // but for k< i terms we haven't multiplied by alpha yet)
    // Actually, we need alpha * (B[i][j] + sum_{k<i} A[k][i]*B[k][j])
    // We have in ymm1: B[i][j] + sum_{k<i} A[k][i]*B[k][j]
    // Multiply by alpha:
    vmulpd  %ymm15, %ymm1, %ymm1

    // Store to B[i][j]
    lea     (%r12,%rbx,8), %r9
    imul    %r14, %r9               // i*n + j
    lea     (%r12,%r9,8), %r10
    vmovsd  %xmm1, (%r10)

    inc     %rbx                    // i++
    jmp     .Lrow_loop

.Lnext_column:
    inc     %rax                    // j++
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
