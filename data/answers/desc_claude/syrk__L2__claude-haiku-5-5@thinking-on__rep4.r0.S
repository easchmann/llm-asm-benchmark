# syrk: C[lower] = alpha * A * A^T + beta * C[lower]
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# SysV arguments: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
#
# For each row i and each j <= i:
#     C[i][j] = beta * C[i][j] + alpha * dot(A[i,:], A[j,:])
# The dot product uses SSE2 packed doubles (2 at a time) with a scalar tail.
# Entries with j > i are never written.

    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12                # r12 = n
    movq %rsi, %r13                # r13 = m
    movq %rdx, %r14                # r14 = C base
    movq %rcx, %r15                # r15 = A base

    testq %r12, %r12
    jle .Ldone

    xorq %rbx, %rbx                # rbx = i
.Lrow:
    cmpq %r12, %rbx
    jge .Ldone

    # rax = &A[i][0] = A + i*m*8
    movq %rbx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r15, %rax

    # r9 = &C[i][0] = C + i*n*8
    movq %rbx, %r9
    imulq %r12, %r9
    shlq $3, %r9
    addq %r14, %r9

    xorq %r10, %r10                # r10 = j
.Lcol:
    cmpq %rbx, %r10                # while j <= i
    jg .Lrow_next

    # rdx = &A[j][0] = A + j*m*8
    movq %r10, %rdx
    imulq %r13, %rdx
    shlq $3, %rdx
    addq %r15, %rdx

    xorpd %xmm2, %xmm2             # xmm2 = packed accumulator
    xorq %rsi, %rsi                # rsi = k
    movq %r13, %r11
    andq $-2, %r11                 # r11 = m rounded down to even

.Lvec:
    cmpq %r11, %rsi
    jge .Ltail
    movupd (%rax,%rsi,8), %xmm3
    movupd (%rdx,%rsi,8), %xmm4
    mulpd %xmm4, %xmm3
    addpd %xmm3, %xmm2
    addq $2, %rsi
    jmp .Lvec

.Ltail:
    cmpq %r13, %rsi
    jge .Lreduce
    movsd (%rax,%rsi,8), %xmm3
    mulsd (%rdx,%rsi,8), %xmm3
    addsd %xmm3, %xmm2
    incq %rsi
    jmp .Ltail

.Lreduce:
    movapd %xmm2, %xmm3
    unpckhpd %xmm3, %xmm3          # xmm3.lo = high lane of xmm2
    addsd %xmm3, %xmm2             # xmm2.lo = dot product
    mulsd %xmm0, %xmm2             # xmm2 = alpha * dot

    movsd (%r9,%r10,8), %xmm5      # xmm5 = C[i][j]
    mulsd %xmm1, %xmm5             # xmm5 = beta * C[i][j]
    addsd %xmm2, %xmm5
    movsd %xmm5, (%r9,%r10,8)

    incq %r10
    jmp .Lcol

.Lrow_next:
    incq %rbx
    jmp .Lrow

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
