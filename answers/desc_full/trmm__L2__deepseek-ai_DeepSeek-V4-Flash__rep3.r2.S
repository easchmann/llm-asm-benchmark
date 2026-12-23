    .text
    .globl trmm
    .type trmm, @function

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

    # Save arguments
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B
    movsd   %xmm0, %xmm14     # alpha (use movsd, not vmovsd)

    # For each column j of B (0..n-1)
    xorq    %r8, %r8          # j = 0

.Lcolumn_loop:
    cmpq    %r13, %r8
    jge     .Ldone

    # For each row i (0..m-1), compute B[i,j] = alpha * (B[i,j] + sum_{k=0}^{i-1} A[k][i] * B[k,j])
    xorq    %r9, %r9          # i = 0

.Lrow_loop:
    cmpq    %r12, %r9
    jge     .Lnext_col

    # Compute address of B[i,j] = B + (i*n + j)*8
    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    leaq    (%r15,%rax,8), %r10  # addr of B[i,j]

    # Load B[i,j]
    movsd   (%r10), %xmm0

    # Multiply by alpha
    mulsd   %xmm14, %xmm0

    # Add contributions from k=0..i-1
    testq   %r9, %r9
    je      .Lstore_row       # i==0, no sum

    xorq    %r11, %r11        # k = 0

.Linner_loop:
    cmpq    %r9, %r11
    jge     .Lstore_row

    # Load A[k][i] from A + (k*m + i)*8
    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    movsd   (%r14,%rax,8), %xmm1

    # Load B[k][j] from B + (k*n + j)*8
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    movsd   (%r15,%rax,8), %xmm2

    # xmm0 += A[k][i] * B[k][j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %r11
    jmp     .Linner_loop

.Lstore_row:
    movsd   %xmm0, (%r10)     # store result

    incq    %r9
    jmp     .Lrow_loop

.Lnext_col:
    incq    %r8
    jmp     .Lcolumn_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size trmm, .-trmm
