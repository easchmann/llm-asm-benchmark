# syrk: C := beta*C (lower triangle) + alpha * A * A^T (lower triangle)
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Each lower-triangle element C[i][j] (j <= i) is updated as
#     C[i][j] = beta*C[i][j] + alpha * dot(A[i][:], A[j][:])
# The dot product is vectorized over k with SSE2 (two packed accumulators,
# 4 elements per iteration, then a 2-element step and a scalar tail).
# No FMA is used, and no calls are made.

    .text
    .globl  syrk
    .type   syrk, @function

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rsi, %r13
    shlq    $3, %r13                # r13 = A row stride in bytes (m*8)
    movq    %rdi, %r14
    shlq    $3, %r14                # r14 = C row stride in bytes (n*8)

    xorq    %r8, %r8                # r8  = i
    movq    %rcx, %r9               # r9  = pointer to A row i
    movq    %rdx, %r10              # r10 = pointer to C row i

.Louter:
    cmpq    %rdi, %r8
    jge     .Ldone

    xorq    %r11, %r11              # r11 = j
    movq    %rcx, %r12              # r12 = pointer to A row j

.Linner:
    cmpq    %r8, %r11
    jg      .Lnext_i                # j > i: finished this row

    # ---- dot product of A row i (r9) and A row j (r12), length m ----
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3
    xorq    %rbx, %rbx              # rbx = k

    leaq    -4(%rsi), %rax
.Lk4:
    cmpq    %rax, %rbx
    jg      .Lk2check
    movupd  (%r9,%rbx,8), %xmm4
    movupd  (%r12,%rbx,8), %xmm5
    mulpd   %xmm4, %xmm5
    addpd   %xmm5, %xmm2
    movupd  16(%r9,%rbx,8), %xmm4
    movupd  16(%r12,%rbx,8), %xmm5
    mulpd   %xmm4, %xmm5
    addpd   %xmm5, %xmm3
    addq    $4, %rbx
    jmp     .Lk4

.Lk2check:
    leaq    -2(%rsi), %rax
    cmpq    %rax, %rbx
    jg      .Lktail
    movupd  (%r9,%rbx,8), %xmm4
    movupd  (%r12,%rbx,8), %xmm5
    mulpd   %xmm4, %xmm5
    addpd   %xmm5, %xmm2
    addq    $2, %rbx

.Lktail:
    cmpq    %rsi, %rbx
    jge     .Lkdone
    movsd   (%r9,%rbx,8), %xmm4
    mulsd   (%r12,%rbx,8), %xmm4
    addsd   %xmm4, %xmm2

.Lkdone:
    addpd   %xmm3, %xmm2            # merge the two accumulators
    movapd  %xmm2, %xmm4
    unpckhpd %xmm4, %xmm4           # xmm4[0] = high lane
    addsd   %xmm2, %xmm4            # xmm4[0] = dot product
    mulsd   %xmm0, %xmm4            # xmm4 = alpha * dot

    # ---- C[i][j] = beta*C[i][j] + alpha*dot ----
    movsd   (%r10,%r11,8), %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r10,%r11,8)

    incq    %r11
    addq    %r13, %r12              # next A row j
    jmp     .Linner

.Lnext_i:
    addq    %r13, %r9               # next A row i
    addq    %r14, %r10              # next C row i
    incq    %r8
    jmp     .Louter

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
