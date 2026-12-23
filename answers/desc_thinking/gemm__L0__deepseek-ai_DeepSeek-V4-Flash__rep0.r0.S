    .text
    .globl gemm
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
# rcx = C, r8 = A, r9 = B

gemm:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Save alpha and beta to stack for reuse
    movsd  %xmm0, -8(%rbp)   # alpha
    movsd  %xmm1, -16(%rbp)  # beta

    # Precompute some stride values in registers
    # nj may be large, but we can compute multiples without overflow checks here
    mov    %rsi, %r10        # r10 = nj
    imul   $8, %r10, %r11    # r11 = nj * 8 (bytes per row for C)

    # Outer loop over i
    xor    %r12, %r12        # i = 0
.Li_loop:
    cmp    %rdi, %r12
    jge    .Ldone            # if i >= ni, done

    # Compute base address for C[i][0] and A[i][0]
    mov    %r12, %rax
    imul   %rsi, %rax        # i * nj
    lea    (%rcx,%rax,8), %r13   # r13 = &C[i][0]
    mov    %r12, %rax
    imul   %rdx, %rax        # i * nk
    lea    (%r8,%rax,8), %r14    # r14 = &A[i][0]

    # Scale beta into all lanes
    movsd  -16(%rbp), %xmm5
    shufpd $0, %xmm5, %xmm5  # broadcast

    # First: multiply each element of row i of C by beta
    xor    %r15, %r15        # j = 0
.Lbeta_loop:
    cmp    %rsi, %r15
    jge    .Lbeta_done
    # C[i][j] *= beta
    movupd (%r13,%r15,8), %xmm0
    mulpd  %xmm5, %xmm0
    movupd %xmm0, (%r13,%r15,8)
    add    $2, %r15
    jmp    .Lbeta_loop
.Lbeta_done:

    # Now: for k = 0..nk-1, for j = 0..nj-1:
    #   C[i][j] += alpha * A[i][k] * B[k][j]
    xor    %r15, %r15        # k = 0
.Lk_loop:
    cmp    %rdx, %r15
    jge    .Lk_done

    # Load a_ik = A[i][k]
    movsd  (%r14,%r15,8), %xmm6   # scalar a_ik
    shufpd $0, %xmm6, %xmm6   # broadcast to all lanes
    # Multiply a_ik by alpha
    movsd  -8(%rbp), %xmm7
    shufpd $0, %xmm7, %xmm7   # broadcast alpha
    mulpd  %xmm7, %xmm6       # xmm6 = alpha * a_ik (broadcast)

    # Prepare B pointer for this k
    mov    %r15, %rax
    imul   %rsi, %rax         # k * nj
    lea    (%r9,%rax,8), %rbx # rbx = &B[k][0]

    # Unrolled inner loop over j, processing 2 elements per iteration
    xor    %rax, %rax         # j = 0
.Lj_loop:
    cmp    %rsi, %rax
    jge    .Lj_done
    # Load B[k][j..j+1] as 2 doubles
    movupd (%rbx,%rax,8), %xmm0   # B[k][j], B[k][j+1]
    mulpd  %xmm6, %xmm0       # alpha * a_ik * B[k][j..j+1]
    movupd (%r13,%rax,8), %xmm1   # C[i][j..j+1]
    addpd  %xmm0, %xmm1
    movupd %xmm1, (%r13,%rax,8)
    add    $2, %rax
    jmp    .Lj_loop
.Lj_done:

    inc    %r15
    jmp    .Lk_loop
.Lk_done:

    inc    %r12
    jmp    .Li_loop
.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
