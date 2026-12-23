# syrk: C := alpha * A * A^T + beta * C, updating only the lower triangle (j <= i)
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# SysV AMD64 arguments:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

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

    movq %rdi, %r12            # r12 = n
    movq %rsi, %r13            # r13 = m
    movq %rdx, %r14            # r14 = C base
    movq %rcx, %r15            # r15 = A base

    xorl %ebx, %ebx            # rbx = i = 0

.Li_loop:
    cmpq %r12, %rbx
    jge  .Ldone

    # r9 = &A[i][0] = A + i*m
    movq %rbx, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r9

    # r11 = &C[i][0] = C + i*n
    movq %rbx, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r11

    xorl %ebp, %ebp            # rbp = j = 0

.Lj_loop:
    cmpq %rbx, %rbp           # while j <= i
    jg   .Li_next

    # r10 = &A[j][0] = A + j*m
    movq %rbp, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r10

    xorpd %xmm2, %xmm2         # xmm2 = dot = 0
    xorl  %r8d, %r8d           # r8 = k = 0

.Lk_loop:
    cmpq %r13, %r8
    jge  .Lk_done
    movsd (%r9,%r8,8), %xmm3   # A[i][k]
    mulsd (%r10,%r8,8), %xmm3  # * A[j][k]
    addsd %xmm3, %xmm2
    incq  %r8
    jmp   .Lk_loop

.Lk_done:
    mulsd %xmm0, %xmm2         # xmm2 = alpha * dot

    movsd (%r11,%rbp,8), %xmm4 # xmm4 = C[i][j]
    mulsd %xmm1, %xmm4         # beta * C[i][j]
    addsd %xmm2, %xmm4         # + alpha * dot
    movsd %xmm4, (%r11,%rbp,8)

    incq %rbp
    jmp  .Lj_loop

.Li_next:
    incq %rbx
    jmp  .Li_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
