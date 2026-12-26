    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    push   %rbp
    mov    %rsp, %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $40, %rsp          # room for locals

    # Save arguments
    mov    %rdi, -16(%rbp)    # m
    mov    %rsi, -24(%rbp)    # n
    mov    %rdx, -32(%rbp)    # A
    mov    %rcx, -40(%rbp)    # B
    movsd  %xmm0, -8(%rbp)    # alpha

    # If m <= 0 or n <= 0, return
    mov    -16(%rbp), %rax
    test   %rax, %rax
    jle    .L_done
    mov    -24(%rbp), %rax
    test   %rax, %rax
    jle    .L_done

    # Use callee-saved registers for loop indices: r12=i, r13=j, r14=k
    xor    %r12, %r12         # i = 0
.L_i_loop:
    mov    -16(%rbp), %rax
    cmp    %rax, %r12
    jge    .L_done

    xor    %r13, %r13         # j = 0
.L_j_loop:
    mov    -24(%rbp), %rax
    cmp    %rax, %r13
    jge    .L_j_done

    # Compute B[i*n + j] address -> r15
    mov    -24(%rbp), %rax
    imul   %r12, %rax         # i*n
    add    %r13, %rax
    mov    -40(%rbp), %rcx
    lea    (%rcx,%rax,8), %r15

    # Load current B element
    movsd  (%r15), %xmm1

    # k loop: k = i+1 .. m-1
    lea    1(%r12), %r14      # k = i+1
.L_k_loop:
    mov    -16(%rbp), %rax
    cmp    %rax, %r14
    jge    .L_k_done

    # A[k*m + i] address -> rdx
    mov    -16(%rbp), %rax
    imul   %r14, %rax         # k*m
    add    %r12, %rax
    mov    -32(%rbp), %rdx
    lea    (%rdx,%rax,8), %rdx

    # B[k*n + j] address -> rcx
    mov    -24(%rbp), %rax
    imul   %r14, %rax         # k*n
    add    %r13, %rax
    mov    -40(%rbp), %rcx
    lea    (%rcx,%rax,8), %rcx

    # Load A and B values
    movsd  (%rdx), %xmm2      # A[k*m+i]
    movsd  (%rcx), %xmm3      # B[k*n+j]

    # B[i*n+j] += A*B
    mulsd  %xmm3, %xmm2
    addsd  %xmm2, %xmm1
    movsd  %xmm1, (%r15)

    inc    %r14
    jmp    .L_k_loop

.L_k_done:
    # B[i*n+j] = alpha * B[i*n+j]
    mulsd  -8(%rbp), %xmm1
    movsd  %xmm1, (%r15)

    inc    %r13
    jmp    .L_j_loop

.L_j_done:
    inc    %r12
    jmp    .L_i_loop

.L_done:
    add    $40, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    ret
