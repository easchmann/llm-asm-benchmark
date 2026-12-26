.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# Arguments:
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A
#   rcx = B

trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Make local copies
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # Broadcast alpha to all lanes
    vbroadcastsd %xmm0, %ymm8   # ymm8 = [alpha, alpha, ...]

    # Outer loop over i (rows of B)
    xorl    %ebx, %ebx          # i = 0
.L_i_loop:
    cmpq    %r12, %rbx
    jge     .L_done

    # Inner loop over j (columns of B)
    xorl    %ebp, %ebp          # j = 0
.L_j_loop:
    cmpq    %r13, %rbp
    jge     .L_j_done

    # Compute index: B[i*n + j]
    movq    %rbx, %rax          # rax = i
    imulq   %r13, %rax          # rax = i*n
    addq    %rbp, %rax          # rax = i*n + j
    leaq    (%r15,%rax,8), %r10 # r10 = &B[i*n + j]

    # Load current B[i*n + j]
    movsd   (%r10), %xmm1       # xmm1 = B[i*n + j]

    # Initialize accumulator sum
    movsd   %xmm1, %xmm2        # xmm2 = sum = B[i*n + j]

    # Loop over k from i+1 to m-1
    movq    %rbx, %rcx          # k = i
    addq    $1, %rcx            # k = i+1
.L_k_loop:
    cmpq    %r12, %rcx
    jge     .L_k_done

    # Compute A[k*m + i] * B[k*n + j]
    # Index for A: (k*m + i) * 8
    movq    %rcx, %rax          # rax = k
    imulq   %r12, %rax          # rax = k*m
    addq    %rbx, %rax          # rax = k*m + i
    leaq    (%r14,%rax,8), %r8  # r8 = &A[k*m + i]
    movsd   (%r8), %xmm3        # xmm3 = A[k*m + i]

    # Index for B: (k*n + j) * 8
    movq    %rcx, %rax          # rax = k
    imulq   %r13, %rax          # rax = k*n
    addq    %rbp, %rax          # rax = k*n + j
    leaq    (%r15,%rax,8), %r9  # r9 = &B[k*n + j]
    movsd   (%r9), %xmm4        # xmm4 = B[k*n + j]

    # Multiply and add
    mulsd   %xmm4, %xmm3        # xmm3 = A[k*m+i] * B[k*n+j]
    addsd   %xmm3, %xmm2        # sum += A*B

    # Increment k
    incq    %rcx
    jmp     .L_k_loop

.L_k_done:
    # Multiply sum by alpha
    mulsd   %xmm0, %xmm2        # sum *= alpha

    # Store back to B[i*n + j]
    movsd   %xmm2, (%r10)

    # Increment j
    incq    %rbp
    jmp     .L_j_loop

.L_j_done:
    # Increment i
    incq    %rbx
    jmp     .L_i_loop

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper                  # clear AVX state
    ret
