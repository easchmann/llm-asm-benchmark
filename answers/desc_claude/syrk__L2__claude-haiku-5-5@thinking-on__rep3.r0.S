    .text
    .globl syrk
    .type  syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# For each i in [0, n) and j in [0, i]:
#   C[i][j] = alpha * sum_k A[i][k]*A[j][k] + beta * C[i][j]
# Entries with j > i are never touched.

syrk:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r15

    mov  %rdi, %r8              # r8  = n
    mov  %rsi, %r9              # r9  = m
    mov  %rdx, %rbp             # rbp = pointer to row i of C (starts at row 0)
    mov  %rcx, %r12             # r12 = pointer to row i of A (starts at row 0)
    lea  (,%r9,8), %rsi         # rsi = byte stride of a row of A (m*8)
    lea  (,%r8,8), %rdi         # rdi = byte stride of a row of C (n*8)
    mov  %r9, %r15
    and  $-2, %r15              # r15 = m rounded down to an even count

    xor  %r10, %r10             # i = 0
.Li:
    cmp  %r8, %r10
    jge  .Ldone
    xor  %r11, %r11             # j = 0
    mov  %rcx, %r13             # r13 = pointer to row j of A (starts at row 0)
.Lj:
    cmp  %r10, %r11
    jg   .Lnexti                # stop once j > i

    xorpd %xmm2, %xmm2          # dot accumulator (2 lanes)
    xor   %rbx, %rbx            # k = 0
    cmp   %r15, %rbx
    jge   .Ltail
.Lk2:
    movupd (%r12,%rbx,8), %xmm3 # A[i][k..k+1]
    movupd (%r13,%rbx,8), %xmm4 # A[j][k..k+1]
    mulpd  %xmm4, %xmm3
    addpd  %xmm3, %xmm2
    add    $2, %rbx
    cmp    %r15, %rbx
    jl     .Lk2
.Ltail:
    cmp  %r9, %rbx
    jge  .Lreduce
    movsd (%r12,%rbx,8), %xmm3
    mulsd (%r13,%rbx,8), %xmm3
    addsd %xmm3, %xmm2
.Lreduce:
    movapd  %xmm2, %xmm3
    unpckhpd %xmm3, %xmm3
    addsd   %xmm3, %xmm2        # xmm2[0] = dot product

    lea   (%rbp,%r11,8), %rax   # rax = &C[i][j]
    mulsd %xmm0, %xmm2          # alpha * dot
    movsd (%rax), %xmm3
    mulsd %xmm1, %xmm3          # beta * C[i][j]
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rax)

    add  %rsi, %r13             # next row of A for j
    inc  %r11
    jmp  .Lj

.Lnexti:
    add  %rsi, %r12             # next row of A for i
    add  %rdi, %rbp             # next row of C for i
    inc  %r10
    jmp  .Li

.Ldone:
    pop  %r15
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
