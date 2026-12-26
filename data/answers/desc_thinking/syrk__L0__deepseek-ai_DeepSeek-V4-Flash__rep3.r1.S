.text
.globl syrk
.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Arguments:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
#   rdx = C, rcx = A

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    # Store arguments
    movq    %rdi, -8(%rbp)     # n
    movq    %rsi, -16(%rbp)    # m
    movq    %rdx, -24(%rbp)    # C
    movq    %rcx, -32(%rbp)    # A
    movsd   %xmm0, -40(%rbp)   # alpha
    movsd   %xmm1, -48(%rbp)   # beta

    # Broadcast beta to ymm1
    vbroadcastsd -48(%rbp), %ymm1

    # Loop over rows i = 0 to n-1
    xorl    %ebx, %ebx         # i = 0
.row_loop:
    cmpq    -8(%rbp), %rbx
    jge     .done

    # Compute i*n for pointer arithmetic
    movq    %rbx, %rax
    imulq   -8(%rbp), %rax     # i*n

    # Pointers for current row of C and A
    movq    -24(%rbp), %r8     # C
    leaq    (%r8,%rax,8), %r8  # &C[i*n]
    movq    -32(%rbp), %r9     # A
    movq    %rbx, %r10
    imulq   -16(%rbp), %r10    # i*m
    leaq    (%r9,%r10,8), %r9  # &A[i*m]

    # First, scale C[i*n + j] *= beta for j = 0 to i
    leal    1(%rbx), %ecx      # i+1 = number of elements in row

    # Handle elements in groups of 4
    movl    %ecx, %r10d
    shrl    $2, %r10d          # number of 4-element groups
    movl    %ecx, %r11d
    andl    $3, %r11d          # remainder after groups of 4

    # Scale groups of 4
    testl   %r10d, %r10d
    je      .scale_remainder
    xorl    %r12d, %r12d       # j = 0
.scale_4:
    vmovupd (%r8,%r12,8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r12,8)
    addl    $4, %r12d
    decl    %r10d
    jnz     .scale_4

.scale_remainder:
    testl   %r11d, %r11d
    je      .scale_done
    xorl    %r12d, %r12d
.scale_scalar:
    movsd   (%r8,%r12,8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%r12,8)
    incl    %r12d
    cmpl    %r11d, %r12d
    jl      .scale_scalar

.scale_done:
    # Now do the k-loop: for k = 0 to m-1
    xorl    %r14d, %r14d       # k = 0
.k_loop:
    cmpq    -16(%rbp), %r14
    jge     .next_row

    # Load alpha*A[i*m+k] and broadcast
    vbroadcastsd -40(%rbp), %ymm2  # ymm2 = [alpha, alpha, alpha, alpha]
    movsd   (%r9,%r14,8), %xmm3
    vbroadcastsd %xmm3, %ymm3  # ymm3 = [aik, aik, aik, aik]

    # Compute alpha*aik
    vmulpd  %ymm3, %ymm2, %ymm4  # ymm4 = alpha*aik replicated

    # Now for j = 0 to i: C[i*n+j] += alpha * aik * A[j*m+k]
    leal    1(%rbx), %ecx      # i+1

    # For each j, we need A[j*m+k]
    movl    %ecx, %r10d
    shrl    $2, %r10d
    movl    %ecx, %r11d
    andl    $3, %r11d

    # Process 4 elements at a time
    testl   %r10d, %r10d
    je      .k_remainder
    xorl    %r12d, %r12d       # j = 0
.k_4:
    # Load C[i*n + j..j+3]
    vmovupd (%r8,%r12,8), %ymm5

    # Load A[j*m+k], A[(j+1)*m+k], A[(j+2)*m+k], A[(j+3)*m+k]
    movq    -32(%rbp), %r15    # A base
    movq    %r12, %rax
    imulq   -16(%rbp), %rax    # j*m
    addq    %r14, %rax         # j*m + k
    vmovsd  (%r15,%rax,8), %xmm6

    movq    %r12, %rax
    incq    %rax
    imulq   -16(%rbp), %rax    # (j+1)*m
    addq    %r14, %rax         # (j+1)*m + k
    vmovsd  (%r15,%rax,8), %xmm7

    movq    %r12, %rax
    addq    $2, %rax
    imulq   -16(%rbp), %rax    # (j+2)*m
    addq    %r14, %rax         # (j+2)*m + k
    vmovsd  (%r15,%rax,8), %xmm8

    movq    %r12, %rax
    addq    $3, %rax
    imulq   -16(%rbp), %rax    # (j+3)*m
    addq    %r14, %rax         # (j+3)*m + k
    vmovsd  (%r15,%rax,8), %xmm9

    # Pack into a vector
    vunpcklpd %xmm7, %xmm6, %xmm6   # xmm6 = [A[j], A[j+1]]
    vunpcklpd %xmm9, %xmm8, %xmm8   # xmm8 = [A[j+2], A[j+3]]
    vinsertf128 $1, %xmm8, %ymm6, %ymm6  # ymm6 = [A[j],A[j+1],A[j+2],A[j+3]]

    # Multiply by alpha*aik
    vmulpd  %ymm6, %ymm4, %ymm6

    # Add to C
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%r12,8)

    addl    $4, %r12d
    decl    %r10d
    jnz     .k_4

.k_remainder:
    testl   %r11d, %r11d
    je      .k_done
    xorl    %r12d, %r12d
.k_scalar:
    # scalar version
    movsd   (%r8,%r12,8), %xmm5
    movq    -32(%rbp), %r15
    movq    %r12, %rax
    imulq   -16(%rbp), %rax
    addq    %r14, %rax
    movsd   (%r15,%rax,8), %xmm6
    mulsd   %xmm6, %xmm4       # multiply by alpha*aik
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r8,%r12,8)
    incl    %r12d
    cmpl    %r11d, %r12d
    jl      .k_scalar

.k_done:
    incl    %r14d
    jmp     .k_loop

.next_row:
    incq    %rbx
    jmp     .row_loop

.done:
    vzeroupper
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size syrk, .-syrk
