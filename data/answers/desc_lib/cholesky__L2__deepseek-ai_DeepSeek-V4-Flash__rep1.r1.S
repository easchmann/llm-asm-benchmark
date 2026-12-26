    .text
    .globl cholesky
cholesky:
    // Arguments:
    //   rdi = n
    //   rsi = A
    // Returns:
    //   rax = 0 on success, or k+1 on failure

    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp            // alignment

    mov    %rdi, %r12          // n
    mov    %rsi, %r13          // A
    xor    %r14d, %r14d        // k loop index (0 .. n-1)

.Lk_loop:
    cmp    %r12, %r14
    jge    .Lsuccess

    // Compute: A[k][k] -= sum_{t<k} A[k][t]^2
    // We will keep running sum in xmm0 (double)
    mov    %r14, %rax
    imul   %r12, %rax          // rax = k*n
    lea    (%r13,%rax,8), %rbx // rbx = &A[k][0]

    // sum = 0.0
    xorpd  %xmm0, %xmm0
    xor    %rcx, %rcx          // t = 0
.Lsum1:
    cmp    %r14, %rcx
    jge    .Ldiag_update
    movsd  (%rbx,%rcx,8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    jmp    .Lsum1

.Ldiag_update:
    movsd  (%rbx,%r14,8), %xmm1   // A[k][k]
    subsd  %xmm0, %xmm1
    // if A[k][k] <= 0 => not positive definite
    xorpd  %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jbe    .Lfail

    sqrtsd %xmm1, %xmm1
    movsd  %xmm1, (%rbx,%r14,8)   // store L[k][k]

    // Now compute for i = k+1 .. n-1:
    //   A[i][k] = (A[i][k] - sum_{t<k} A[i][t]*A[k][t]) / A[k][k]
    lea    1(%r14), %r15        // i = k+1
.Li_loop:
    cmp    %r12, %r15
    jge    .Lnext_k

    // compute sum
    xorpd  %xmm3, %xmm3
    xor    %rcx, %rcx
.Lsum2:
    cmp    %r14, %rcx
    jge    .Ldo_div
    // A[i][t] * A[k][t]
    mov    %r15, %rax
    imul   %r12, %rax
    lea    (%r13,%rax,8), %rdx   // &A[i][0]
    movsd  (%rdx,%rcx,8), %xmm4
    movsd  (%rbx,%rcx,8), %xmm5
    mulsd  %xmm5, %xmm4
    addsd  %xmm4, %xmm3
    inc    %rcx
    jmp    .Lsum2

.Ldo_div:
    // A[i][k] - sum
    mov    %r15, %rax
    imul   %r12, %rax
    lea    (%r13,%rax,8), %rdx   // &A[i][0]
    movsd  (%rdx,%r14,8), %xmm4
    subsd  %xmm3, %xmm4
    // divide by A[k][k]
    movsd  (%rbx,%r14,8), %xmm5
    divsd  %xmm5, %xmm4
    movsd  %xmm4, (%rdx,%r14,8)  // store L[i][k]

    inc    %r15
    jmp    .Li_loop

.Lnext_k:
    inc    %r14
    jmp    .Lk_loop

.Lsuccess:
    xor    %eax, %eax
    jmp    .Lend

.Lfail:
    mov    %r14, %rax
    inc    %rax                 // k+1
.Lend:
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
