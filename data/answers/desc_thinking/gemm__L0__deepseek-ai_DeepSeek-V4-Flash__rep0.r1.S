    .text
    .globl gemm
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
# rcx = C, r8 = A, r9 = B

gemm:
    # Save callee-saved registers
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Save parameters that are in volatile registers
    mov    %rdi, %r10        # r10 = ni
    mov    %rsi, %r11        # r11 = nj
    mov    %rdx, %r12        # r12 = nk
    movsd  %xmm0, -8(%rbp)   # alpha
    movsd  %xmm1, -16(%rbp)  # beta
    mov    %rcx, %r13        # r13 = C
    mov    %r8, %r14         # r14 = A
    mov    %r9, %r15         # r15 = B

    # Process each row i
    xor    %rbx, %rbx        # i = 0
.Li_loop:
    cmp    %r10, %rbx
    jge    .Ldone

    # Compute base addresses for this row
    mov    %rbx, %rax
    imul   %r11, %rax        # i * nj
    lea    (%r13,%rax,8), %rcx   # rcx = &C[i][0]

    # Scale row of C by beta
    movsd  -16(%rbp), %xmm7
    # broadcast beta via shufpd
    pshufd $0x00, %xmm7, %xmm7

    xor    %rdx, %rdx        # j = 0
.Lbeta_loop:
    cmp    %r11, %rdx
    jge    .Lbeta_done
    movsd  (%rcx,%rdx,8), %xmm0
    mulsd  %xmm7, %xmm0
    movsd  %xmm0, (%rcx,%rdx,8)
    inc    %rdx
    jmp    .Lbeta_loop
.Lbeta_done:

    # Compute A row pointer
    mov    %rbx, %rax
    imul   %r12, %rax        # i * nk
    lea    (%r14,%rax,8), %r8    # r8 = &A[i][0]

    # Scale beta for A row - not needed, beta already applied to C

    # Now compute C += alpha * A[i][k] * B[k][j] for all k,j
    xor    %r9, %r9          # k = 0
.Lk_loop:
    cmp    %r12, %r9
    jge    .Lk_done

    # Load a_ik = A[i][k]
    movsd  (%r8,%r9,8), %xmm6
    # Multiply by alpha
    mulsd  -8(%rbp), %xmm6   # xmm6 = alpha * a_ik

    # Compute B[k][0] pointer
    mov    %r9, %rax
    imul   %r11, %rax        # k * nj
    lea    (%r15,%rax,8), %rsi    # rsi = &B[k][0]

    # Inner loop over j
    xor    %rdi, %rdi        # j = 0
.Lj_loop:
    cmp    %r11, %rdi
    jge    .Lj_done
    
    # Load B[k][j], multiply by alpha*a_ik, add to C[i][j]
    movsd  (%rsi,%rdi,8), %xmm0
    mulsd  %xmm6, %xmm0
    movsd  (%rcx,%rdi,8), %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%rcx,%rdi,8)
    
    inc    %rdi
    jmp    .Lj_loop
.Lj_done:

    inc    %r9
    jmp    .Lk_loop
.Lk_done:

    inc    %rbx
    jmp    .Li_loop
.Ldone:
    # Restore callee-saved registers
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
