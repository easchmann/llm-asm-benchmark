# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V AMD64: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
# Updates the lower triangle (j <= i) of the n x n row-major matrix C:
#   C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]

    .text
    .globl syrk
    .type  syrk, @function

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rsi, %r15
    shlq  $3, %r15              # r15 = m*8  (row stride of A in bytes)
    movq  %rdi, %r14
    shlq  $3, %r14              # r14 = n*8  (row stride of C in bytes)

    xorq  %r8, %r8              # i = 0
    movq  %rcx, %r11            # r11 = &A[i][0]
    movq  %rdx, %r13            # r13 = &C[i][0]

.Li_loop:
    cmpq  %rdi, %r8             # while i < n
    jge   .Ldone

    xorq  %r9, %r9              # j = 0
    movq  %rcx, %r12            # r12 = &A[j][0]

.Lj_loop:
    cmpq  %r8, %r9              # while j <= i
    jg    .Li_next

    xorpd %xmm2, %xmm2          # s = 0.0
    xorq  %r10, %r10            # k = 0
.Lk_loop:
    cmpq  %rsi, %r10            # while k < m
    jge   .Lk_done
    movsd (%r11,%r10,8), %xmm3  # A[i][k]
    mulsd (%r12,%r10,8), %xmm3  # * A[j][k]
    addsd %xmm3, %xmm2          # s += product
    incq  %r10
    jmp   .Lk_loop

.Lk_done:
    mulsd %xmm0, %xmm2          # xmm2 = alpha * s
    movsd (%r13,%r9,8), %xmm4   # xmm4 = C[i][j]
    mulsd %xmm1, %xmm4          # xmm4 = beta * C[i][j]
    addsd %xmm2, %xmm4          # xmm4 += alpha * s
    movsd %xmm4, (%r13,%r9,8)   # C[i][j] = result

    incq  %r9
    addq  %r15, %r12            # advance to next row of A
    jmp   .Lj_loop

.Li_next:
    incq  %r8
    addq  %r15, %r11           # next row of A
    addq  %r14, %r13           # next row of C
    jmp   .Li_loop

.Ldone:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
