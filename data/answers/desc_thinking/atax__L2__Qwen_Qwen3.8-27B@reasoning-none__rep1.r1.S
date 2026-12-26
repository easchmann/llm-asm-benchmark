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
    mov     %rbp, %rsp
    sub     $16, %rsp          # align / spill space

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
    add     %r14, %rax         # rax = A + i*n

    # Compute dot product of row and x
    xorps   %xmm0, %xmm0       # accumulator

    # Loop: for j = 0 to n-1
    xor     %r11, %r11         # j counter
    test    %r13, %r13
    jz      .Lrow_dot_done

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
    test    %r12, %r12
    jz      .Lcol_dot_done

    .Lcol_dot:
    cmp     %r12, %r11
    jae     .Lcol_dot_done
    # Load A[i*n + j]:
    # offset = i*n + j
    mov     %r11, %rax
    imul    %r13, %rax
    add     %r10, %rax         # rax = i*n + j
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
    add     $16, %rsp
    pop     %r11
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size atax, .-atax
