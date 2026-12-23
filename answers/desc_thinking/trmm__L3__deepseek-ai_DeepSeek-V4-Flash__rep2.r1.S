.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8      # m
    movq    %rsi, %r9      # n
    movq    %rdx, %r10     # A
    movq    %rcx, %r11     # B

    # Loop over columns of B (k = 0 .. n-1)
    xorl    %r12d, %r12d   # k = 0
.Lk_loop:
    cmpq    %r9, %r12
    jge     .Ldone

    # Loop over rows i = 0 .. m-1
    xorl    %r13d, %r13d   # i = 0
.Li_loop:
    cmpq    %r8, %r13
    jge     .Lnext_k

    # Compute B[i][k] = alpha * ( B[i][k] + sum_{t=i+1}^{m-1} A[t*m + i] * B[t*n + k] )
    # Compute offset for B[i][k] = i*n + k
    movq    %r13, %rax
    imulq   %r9, %rax
    addq    %r12, %rax
    movsd   (%r11, %rax, 8), %xmm1   # load B[i][k]

    # Inner loop over t = i+1 .. m-1
    movq    %r13, %rbx
    incq    %rbx                    # t = i+1

.Lt_loop:
    cmpq    %r8, %rbx
    jge     .Lstore

    # Compute A[t*m + i]
    movq    %rbx, %rcx
    imulq   %r8, %rcx
    addq    %r13, %rcx
    movsd   (%r10, %rcx, 8), %xmm2  # A[t][i]

    # Compute B[t*n + k]
    movq    %rbx, %rdx
    imulq   %r9, %rdx
    addq    %r12, %rdx
    movsd   (%r11, %rdx, 8), %xmm3  # B[t][k]

    mulsd   %xmm3, %xmm2            # A[t][i] * B[t][k]
    addsd   %xmm2, %xmm1            # acc += product

    incq    %rbx
    jmp     .Lt_loop

.Lstore:
    # Multiply accumulator by alpha and store back
    mulsd   %xmm0, %xmm1
    # Recompute B[i][k] offset = i*n + k
    movq    %r13, %rax
    imulq   %r9, %rax
    addq    %r12, %rax
    movsd   %xmm1, (%r11, %rax, 8)

    incq    %r13
    jmp     .Li_loop

.Lnext_k:
    incq    %r12
    jmp     .Lk_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
