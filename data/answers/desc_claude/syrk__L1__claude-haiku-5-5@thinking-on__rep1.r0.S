# syrk: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k], for j <= i
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# SysV AMD64 arguments:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Register use:
#   r8  = byte stride of a row of A (m*8)
#   r9  = byte stride of a row of C (n*8)
#   r10 = i (outer row index)
#   r11 = pointer to row A[i]
#   r13 = pointer to row C[i]
#   r14 = j (column index)
#   r15 = pointer to row A[j]
#   rbx = k (inner index)
#   rbp = loop bound scratch
#   xmm2, xmm3 = partial dot-product accumulators (SSE2 packed)
#   xmm4..xmm7 = temporaries

    .text
    .globl syrk
    .type  syrk, @function

syrk:
    pushq %rbx
    pushq %rbp
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rsi, %r8
    shlq  $3, %r8              # r8 = m*8   (bytes per row of A)
    movq  %rdi, %r9
    shlq  $3, %r9              # r9 = n*8   (bytes per row of C)
    xorq  %r10, %r10           # i = 0

.Louter:
    cmpq  %rdi, %r10
    jge   .Ldone

    movq  %r10, %rax
    imulq %r8, %rax
    leaq  (%rcx,%rax), %r11    # r11 = A + i*rowA

    movq  %r10, %rax
    imulq %r9, %rax
    leaq  (%rdx,%rax), %r13    # r13 = C + i*rowC

    xorq  %r14, %r14           # j = 0
    movq  %rcx, %r15           # r15 = A + j*rowA (j = 0)

.Linner:
    cmpq  %r10, %r14           # while j <= i
    jg    .Lnextrow

    # ---- dot product of A[i] and A[j] over k in [0, m) ----
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    xorq  %rbx, %rbx           # k = 0

    movq  %rsi, %rbp
    andq  $-4, %rbp            # rbp = m & ~3

.Lk4:
    cmpq  %rbp, %rbx
    jge   .Lk2check
    movupd   (%r11,%rbx,8), %xmm4
    movupd   (%r15,%rbx,8), %xmm5
    mulpd    %xmm5, %xmm4
    addpd    %xmm4, %xmm2
    movupd   16(%r11,%rbx,8), %xmm6
    movupd   16(%r15,%rbx,8), %xmm7
    mulpd    %xmm7, %xmm6
    addpd    %xmm6, %xmm3
    addq  $4, %rbx
    jmp   .Lk4

.Lk2check:
    movq  %rsi, %rbp
    andq  $-2, %rbp
    cmpq  %rbp, %rbx
    jge   .Lk1
    movupd   (%r11,%rbx,8), %xmm4
    movupd   (%r15,%rbx,8), %xmm5
    mulpd    %xmm5, %xmm4
    addpd    %xmm4, %xmm2
    addq  $2, %rbx

.Lk1:
    cmpq  %rsi, %rbx
    jge   .Lreduce
    movsd    (%r11,%rbx,8), %xmm4
    mulsd    (%r15,%rbx,8), %xmm4
    addsd    %xmm4, %xmm2

.Lreduce:
    addpd    %xmm3, %xmm2      # merge accumulators
    movapd   %xmm2, %xmm3
    unpckhpd %xmm3, %xmm3      # xmm3 low = high lane of xmm2
    addsd    %xmm3, %xmm2      # xmm2 low = full dot product

    # ---- C[i][j] = beta*C[i][j] + alpha*dot ----
    mulsd    %xmm0, %xmm2      # alpha * dot
    movsd    (%r13,%r14,8), %xmm4
    mulsd    %xmm1, %xmm4      # beta * C[i][j]
    addsd    %xmm2, %xmm4
    movsd    %xmm4, (%r13,%r14,8)

    incq  %r14
    addq  %r8, %r15            # advance A[j] pointer to next row
    jmp   .Linner

.Lnextrow:
    incq  %r10
    jmp   .Louter

.Ldone:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %rbp
    popq  %rbx
    ret

    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
