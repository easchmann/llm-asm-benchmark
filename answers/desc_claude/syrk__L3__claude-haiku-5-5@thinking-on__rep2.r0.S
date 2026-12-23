# syrk: C_lower = alpha * A * A^T + beta * C_lower   (x86-64, SysV ABI, AT&T syntax)
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# For each i in [0, n) and j in [0, i]:
#   C[i][j] = alpha * dot(A[i][0..m), A[j][0..m)) + beta * C[i][j]
# Entries with j > i are not touched.

    .text
    .globl syrk
    .type  syrk, @function

syrk:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    testq %rdi, %rdi
    jle   .Lret                 # n <= 0: nothing to do

    movq %rdi, %r8              # r8  = n
    movq %rsi, %r9              # r9  = m
    movq %rsi, %r10
    shlq $3, %r10               # r10 = byte stride of a row of A
    movq %rdi, %r11
    shlq $3, %r11               # r11 = byte stride of a row of C

    movq %rcx, %rbp             # rbp = A base
    movq %rcx, %r12             # r12 = &A[i][0]  (row i pointer)
    movq %rdx, %r13             # r13 = &C[i][0]  (row i pointer)
    xorl %eax, %eax             # rax = i

.Li:
    cmpq %r8, %rax
    jge  .Lret                  # i >= n: done

    xorl %ebx, %ebx            # rbx = j
    movq %rbp, %r14             # r14 = &A[j][0]  (row j pointer)

.Lj:
    cmpq %rax, %rbx
    jg   .Lnexti                # j > i: next row

    # ---- dot = sum_k A[i][k] * A[j][k] ----
    movq %r12, %rsi             # rsi -> A[i][k]
    movq %r14, %rcx             # rcx -> A[j][k]
    movq %r9, %rdi              # rdi = remaining k count = m
    xorpd %xmm2, %xmm2          # accumulator 0 (2 lanes)
    xorpd %xmm3, %xmm3          # accumulator 1 (2 lanes)

.Ldot4:
    cmpq $4, %rdi
    jl   .Ldot2
    movupd   (%rsi), %xmm4
    movupd   (%rcx), %xmm5
    mulpd    %xmm5, %xmm4
    addpd    %xmm4, %xmm2
    movupd 16(%rsi), %xmm6
    movupd 16(%rcx), %xmm7
    mulpd    %xmm7, %xmm6
    addpd    %xmm6, %xmm3
    addq $32, %rsi
    addq $32, %rcx
    subq $4, %rdi
    jmp  .Ldot4

.Ldot2:
    cmpq $2, %rdi
    jl   .Ldot1
    movupd (%rsi), %xmm4
    movupd (%rcx), %xmm5
    mulpd  %xmm5, %xmm4
    addpd  %xmm4, %xmm2
    addq $16, %rsi
    addq $16, %rcx
    subq $2, %rdi

.Ldot1:
    testq %rdi, %rdi
    jz    .Lreduce
    movsd (%rsi), %xmm4
    mulsd (%rcx), %xmm4
    addsd %xmm4, %xmm2

.Lreduce:
    addpd  %xmm3, %xmm2         # merge accumulators: [lo, hi]
    movapd %xmm2, %xmm3
    unpckhpd %xmm3, %xmm3       # xmm3.lo = xmm2.hi
    addsd  %xmm3, %xmm2         # xmm2.lo = dot

    # ---- C[i][j] = alpha * dot + beta * C[i][j] ----
    mulsd  %xmm0, %xmm2         # alpha * dot
    movsd  (%r13,%rbx,8), %xmm5 # C[i][j]
    mulsd  %xmm1, %xmm5         # beta * C[i][j]
    addsd  %xmm5, %xmm2
    movsd  %xmm2, (%r13,%rbx,8)

    addq  $1, %rbx
    addq  %r10, %r14            # next row of A (j+1)
    jmp   .Lj

.Lnexti:
    addq  $1, %rax
    addq  %r10, %r12           # next row of A (i+1)
    addq  %r11, %r13           # next row of C (i+1)
    jmp   .Li

.Lret:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
