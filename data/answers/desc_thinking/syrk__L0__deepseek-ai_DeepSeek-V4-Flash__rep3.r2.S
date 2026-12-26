.text
.globl syrk
.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Arguments:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
#   rdx = C, rcx = A

syrk:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Store arguments
    movq    %rdi, -8(%rbp)     # n
    movq    %rsi, -16(%rbp)    # m
    movq    %rdx, -24(%rbp)    # C
    movq    %rcx, -32(%rbp)    # A
    movsd   %xmm0, -40(%rbp)   # alpha
    movsd   %xmm1, -48(%rbp)   # beta

    # Loop over rows i = 0 to n-1
    xorl    %ebx, %ebx         # i = 0
.row_loop:
    cmpq    -8(%rbp), %rbx
    jge     .done

    # Compute i*n for pointer arithmetic
    movq    %rbx, %rax
    imulq   -8(%rbp), %rax     # i*n

    # Pointer to C[i*n]
    movq    -24(%rbp), %r8
    leaq    (%r8,%rax,8), %r8  # &C[i*n]

    # Pointer to A[i*m]
    movq    -32(%rbp), %r9
    movq    %rbx, %r10
    imulq   -16(%rbp), %r10    # i*m
    leaq    (%r9,%r10,8), %r9  # &A[i*m]

    # First, scale C[i*n + j] *= beta for j = 0 to i
    movq    %rbx, %rcx         # j = 0
    movsd   -48(%rbp), %xmm1   # beta

.scale_loop:
    cmpq    %rbx, %rcx
    jg      .scale_done
    movsd   (%r8,%rcx,8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%rcx,8)
    incq    %rcx
    jmp     .scale_loop
.scale_done:

    # Now do the k-loop: for k = 0 to m-1
    xorl    %r14d, %r14d       # k = 0
.k_loop:
    cmpq    -16(%rbp), %r14
    jge     .next_row

    # Load alpha * A[i*m + k]
    movsd   -40(%rbp), %xmm2   # alpha
    movsd   (%r9,%r14,8), %xmm3 # A[i*m+k]
    mulsd   %xmm3, %xmm2       # xmm2 = alpha * A[i*m+k]

    # Now for j = 0 to i: C[i*n+j] += alpha * aik * A[j*m+k]
    xorl    %r15d, %r15d       # j = 0
.j_loop:
    cmpq    %rbx, %r15
    jg      .j_done

    # Load C[i*n + j]
    movsd   (%r8,%r15,8), %xmm0

    # Compute address of A[j*m + k]
    movq    %r15, %rax
    imulq   -16(%rbp), %rax    # j*m
    addq    %r14, %rax         # j*m + k
    movq    -32(%rbp), %rdi
    movsd   (%rdi,%rax,8), %xmm1  # A[j*m+k]

    # Compute contribution: alpha * aik * A[j*m+k]
    mulsd   %xmm2, %xmm1       # xmm1 = alpha * aik * A[j*m+k]

    # Add to C
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%r15,8)

    incq    %r15
    jmp     .j_loop
.j_done:

    incq    %r14
    jmp     .k_loop

.next_row:
    incq    %rbx
    jmp     .row_loop

.done:
    # Restore callee-saved registers
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size syrk, .-syrk
