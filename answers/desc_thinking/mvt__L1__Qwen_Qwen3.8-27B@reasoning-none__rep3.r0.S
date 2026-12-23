# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# System V AMD64 ABI:
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A

    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13          # r13 = n
    movq    %rsi, %r14          # r14 = x1
    movq    %rdx, %r15          # r15 = x2
    movq    %rcx, %rbp          # rbp = y_1
    movq    %r8, %rbx           # rbx = y_2
    movq    %r9, %r12           # r12 = A

    # First part: for each i, x1[i] += sum_j A[i*n + j] * y_1[j]
    # Loop i from 0 to n-1
    # We'll do a simple scalar loop. n can be any positive integer.

    # Initialize i = 0
    movq    $0, %rax            # rax = i

1:
    # inner loop: accumulate dot product for row i
    # acc = 0.0
    xorpd   %xmm4, %xmm4        # accumulator (xmm4)
    movq    $0, %rcx            # rcx = j
2:
    # load A[i*n + j]
    # addr = A + (i*n + j) * 8
    # We can compute: base = A + i*n*8, then offset j*8
    # Let's compute row_ptr = A + i * n * 8
    # We'll recompute each outer iteration.
    movq    %r13, %rdx          # rdx = n
    imulq   %rax, %rdx          # rdx = i * n
    leaq    8(%rdx), %rdx       # rdx = i*n + 1 (we'll adjust)
    # Actually let's just compute address directly
    # addr = r12 + (rax * r13 + rcx) * 8
    movq    %r13, %rdx
    imulq   %rax, %rdx          # rdx = i * n
    addq    %rcx, %rdx          # rdx = i*n + j
    salq    $3, %rdx            # rdx = (i*n+j)*8
    leaq    (%r12, %rdx), %rdx  # rdx = &A[i*n+j]
    movsd   (%rdx), %xmm5       # xmm5 = A[i*n+j]

    # load y_1[j]
    leaq    8(%rcx), %rsi       # temporary, we'll use rsi carefully
    # Actually let's use a different register
    movq    %rcx, %rsi
    salq    $3, %rsi            # rsi = j*8
    leaq    (%rbp, %rsi), %rsi  # rsi = &y_1[j]
    movsd   (%rsi), %xmm6       # xmm6 = y_1[j]

    mulsd   %xmm6, %xmm5        # xmm5 = A[i][j] * y_1[j]
    addsd   %xmm5, %xmm4        # acc += product

    incq    %rcx
    cmpq    %r13, %rcx
    jne     2b

    # Now add acc to x1[i]
    # x1_addr = x1 + i*8
    movq    %rax, %rsi
    salq    $3, %rsi            # rsi = i*8
    leaq    (%r14, %rsi), %rsi  # rsi = &x1[i]
    movsd   (%rsi), %xmm5       # xmm5 = x1[i]
    addsd   %xmm4, %xmm5        # xmm5 = x1[i] + acc
    movsd   %xmm5, (%rsi)       # x1[i] = xmm5

    incq    %rax
    cmpq    %r13, %rax
    jne     1b

    # Second part: for each i, x2[i] += sum_j A[j*n + i] * y_2[j]
    # Loop i from 0 to n-1
    movq    $0, %rax            # rax = i (column index)

3:
    # inner loop: accumulate dot product for column i
    xorpd   %xmm4, %xmm4        # accumulator
    movq    $0, %rcx            # rcx = j (row index)
4:
    # load A[j*n + i]
    # addr = A + (j*n + i) * 8
    movq    %r13, %rdx
    imulq   %rcx, %rdx          # rdx = j * n
    addq    %rax, %rdx          # rdx = j*n + i
    salq    $3, %rdx            # rdx = (j*n+i)*8
    leaq    (%r12, %rdx), %rdx  # rdx = &A[j*n+i]
    movsd   (%rdx), %xmm5       # xmm5 = A[j][i]

    # load y_2[j]
    movq    %rcx, %rsi
    salq    $3, %rsi            # rsi = j*8
    leaq    (%rbx, %rsi), %rsi  # rsi = &y_2[j]
    movsd   (%rsi), %xmm6       # xmm6 = y_2[j]

    mulsd   %xmm6, %xmm5        # xmm5 = A[j][i] * y_2[j]
    addsd   %xmm5, %xmm4        # acc += product

    incq    %rcx
    cmpq    %r13, %rcx
    jne     4b

    # Now add acc to x2[i]
    # x2_addr = x2 + i*8
    movq    %rax, %rsi
    salq    $3, %rsi            # rsi = i*8
    leaq    (%r15, %rsi), %rsi  # rsi = &x2[i]
    movsd   (%rsi), %xmm5       # xmm5 = x2[i]
    addsd   %xmm4, %xmm5        # xmm5 = x2[i] + acc
    movsd   %xmm5, (%rsi)       # x2[i] = xmm5

    incq    %rax
    cmpq    %r13, %rax
    jne     3b

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack, "", %progbits
