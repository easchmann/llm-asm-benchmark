    .text
    .globl atax
    .type atax, @function

# atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V x86-64 calling convention:
#   %rdi = m
#   %rsi = n
#   %rdx = A
#   %rcx = x
#   %r8  = y
#   %r9  = tmp
#
# Computes y = A^T * (A * x)
# Step 1: tmp[i] = sum_j A[i*n+j] * x[j]   (i = 0..m-1)
# Step 2: y[j] = sum_i A[i*n+j] * tmp[i]   (j = 0..n-1)

atax:
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r10
    push    %r11

    mov     %rdi, %r12         # m
    mov     %rsi, %r13         # n
    mov     %rdx, %r14         # A
    mov     %rcx, %r15         # x
    # %r8 = y, %r9 = tmp

    # Step 1: tmp = A * x
    # For each row i of A, compute dot product with x, store in tmp[i]
    #
    # tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]

    xor     %r10, %r10         # row index i
    .Lrow_loop:
    cmp     %r12, %r10
    jae     .Lstep1_done

    # row_start = A + i*n
    mov     %r14, %rax
    imul    %r13, %rax
    lea     (%r14,%rax,8), %rax   # rax = A + i*n*8 (pointer to start of row i)

    # Compute dot product of row and x
    xorps   %xmm0, %xmm0       # accumulator

    # Loop: for j = 0 to n-1
    xor     %r11, %r11         # j counter
    .Ldot_f:
    cmp     %r13, %r11
    jae     .Lrow_dot_done
    # j = %r11
    movsd   (%rax,%r11,8), %xmm1    # A[row + j]
    movsd   (%r15,%r11,8), %xmm2    # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r11
    jmp     .Ldot_f
    .Lrow_dot_done:
    # Store tmp[i] = %xmm0
    movsd   %xmm0, (%r9,%r10,8)
    inc     %r10
    jmp     .Lrow_loop
    .Lstep1_done:

    # Step 2: y[j] = sum_i A[i*n+j] * tmp[i]
    # For each column j, compute dot product of column j of A with tmp.
    # Column j of A is A[i*n + j] for i=0..m-1.
    # This is a strided access (stride = n doubles).

    xor     %r10, %r10         # column index j
    .Lcol_loop:
    cmp     %r13, %r10
    jae     .Ldone

    # Compute y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
    xorps   %xmm0, %xmm0
    xor     %r11, %r11         # i = 0
    .Lcol_dot:
    cmp     %r12, %r11
    jae     .Lcol_dot_done
    # Load A[i*n + j]:
    # offset in elements = i*n + j
    # byte offset = (i*n + j) * 8 = i*(n*8) + j*8
    mov     %r11, %rax
    imul    %r13, %rax         # rax = i*n
    add     %r10, %rax         # rax = i*n + j (element index)
    movsd   (%r14,%rax,8), %xmm1   # A[i*n+j]
    movsd   (%r9,%r11,8), %xmm2    # tmp[i]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r11
    jmp     .Lcol_dot
    .Lcol_dot_done:
    # Store y[j]
    movsd   %xmm0, (%r8,%r10,8)
    inc     %r10
    jmp     .Lcol_loop

    .Ldone:
    pop     %r11
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size atax, .-atax
