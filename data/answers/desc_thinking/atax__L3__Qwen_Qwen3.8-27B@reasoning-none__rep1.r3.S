    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V x86-64 ABI:
# rdi = m
# rsi = n
# rdx = A
# rcx = x
# r8  = y
# r9  = tmp
#
# Computes: y = A^T * (A * x)
#
# Step 1: tmp[i] = sum_j A[i*n + j] * x[j]   for i in [0, m)
# Step 2: y[j]   = sum_i A[i*n + j] * tmp[i]  for j in [0, n)

atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments into callee-saved registers
    movq    %rdi, %rbx      # rbx  = m
    movq    %rsi, %r12      # r12  = n
    movq    %rdx, %r13      # r13  = A
    movq    %rcx, %r14      # r14  = x
    movq    %r8,  %r15      # r15  = y
    movq    %r9,  %rbp      # rbp  = tmp

    # r10 = n * 8 (stride for moving down a column in step 2)
    movq    %r12, %r10
    salq    $3, %r10        # r10 = n * 8

    # ------------------------------------------------------------------
    # Step 1: tmp[i] = sum_j A[i*n + j] * x[j]   for i in [0, m)
    # ------------------------------------------------------------------
    xorq    %rax, %rax       # i = 0
.step1_i:
    cmpq    %rbx, %rax       # if i >= m, done
    jge     .step1_done

    # rdx = &A[i*n]
    movq    %rax, %r11
    imulq   %r12, %r11       # r11 = i * n
    leaq    (%r13,%r11,8), %rdx   # rdx = &A[i*n]

    # rcx = x
    movq    %r14, %rcx

    # accumulator
    xorpd   %xmm0, %xmm0

    # j loop: count = n
    movq    %r12, %r11       # r11 = n (remaining iterations)
.step1_j:
    testq   %r11, %r11
    jle     .step1_j_done

    movsd   (%rdx), %xmm1
    movsd   (%rcx), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r11
    jmp     .step1_j
.step1_j_done:
    movsd   %xmm0, (%rbp,%rax,8)   # tmp[i] = accumulator
    incq    %rax
    jmp     .step1_i
.step1_done:

    # ------------------------------------------------------------------
    # Step 2: y[j] = sum_i A[i*n + j] * tmp[i]   for j in [0, n)
    # ------------------------------------------------------------------
    xorq    %rax, %rax       # j = 0
.step2_j:
    cmpq    %r12, %rax       # if j >= n, done
    jge     .step2_done

    # rdx = &A[j]  (first element of column j)
    leaq    (%r13,%rax,8), %rdx

    # rcx = tmp
    movq    %rbp, %rcx

    # accumulator
    xorpd   %xmm0, %xmm0

    # i loop: count = m
    movq    %rbx, %r11       # r11 = m (remaining iterations)
.step2_i:
    testq   %r11, %r11
    jle     .step2_i_done

    movsd   (%rdx), %xmm1
    movsd   (%rcx), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    addq    $8, %rcx
    addq    %r10, %rdx       # move down one row in A (stride = n*8)
    decq    %r11
    jmp     .step2_i
.step2_i_done:
    movsd   %xmm0, (%r15,%rax,8)   # y[j] = accumulator
    incq    %rax
    jmp     .step2_j
.step2_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
