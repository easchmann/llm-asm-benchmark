.code64
.text
.globl trmm
.type trmm, @function

trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    # Computes: B = alpha * A^T * B  (A is unit lower triangular, m x m)
    #
    # (A^T * B)[i][j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    # Process rows top-to-bottom so that rows k>i still hold original values.

    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Set up working registers
    movq %rdi, %r12      # r12 = m
    movq %rsi, %rbx      # rbx = n
    movq %rdx, %r13      # r13 = A base
    movq %rcx, %r14      # r14 = B base

    # Store alpha on stack (for repeated broadcast)
    subq $16, %rsp
    movlpd %xmm0, (%rsp)

    # Outer loop: for i = 0 to m-1
    xorl %ebp, %ebp

.outer:
    cmpl %ebp, %r12d
    jge  .finish

    # rsi = &B[i][0]
    imulq %rbx, %rsi
    leaq (%r14, %rsi, 8), %rsi

    # Number of 4-double (ymm) column groups
    movq %rbx, %r15
    shrl $2, %r15

    # --- Vectorized part: process 4 columns at a time ---
    xorl %ecx, %ecx      # rcx = column group index

.col4:
    cmpl %ecx, %r15d
    jge  .tail

    # Load B[i][rcx*4 .. rcx*4+3] into ymm0 as accumulator
    movdqu (%rsi, %rcx, 32), %ymm0

    # k loop: k = i+1 to m-1
    movq %r12, %r8
    subq %rbp, %r8
    decq %r8               # r8 = m - 1 - i (number of k iterations)
    jz   .scale

    # a_ptr = &A[(i+1)*m + i]
    leaq (%rbp, 1), %rax
    imulq %r12, %rax
    addq %rbp, %rax
    leaq (%r13, %rax, 8), %rax

    # b_ptr = &B[(i+1)*n + 0]
    leaq (%rbp, 1), %rdx
    imulq %rbx, %rdx
    leaq (%r14, %rdx, 8), %rdx

.kloop:
    vbroadcastsd (%rax), %ymm5
    movdqu (%rdx, %rcx, 32), %ymm4
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm0, %ymm4, %ymm0

    leaq (%rax, %r12, 8), %rax     # a_ptr += m*8
    leaq (%rdx, %rbx, 8), %rdx     # b_ptr += n*8

    decq %r8
    jnz  .kloop

.scale:
    vbroadcastsd (%rsp), %ymm6
    vmulpd %ymm0, %ymm6, %ymm0
    movdqu %ymm0, (%rsi, %rcx, 32)

    incl %ecx
    jmp  .col4

    # --- Scalar tail: remaining n % 4 columns ---
.tail:
    movq %r15, %r8
    shlq $2, %r8               # r8 = first tail column

.tail_loop:
    cmpq %rbx, %r8
    jge  .next_row

    # Accumulate B[i][r8] + sum A[k][i]*B[k][r8]
    movsd (%rsi, %r8, 8), %xmm0

    movq %r12, %r9
    subq %rbp, %r9
    decq %r9
    jz   .scale_tail

    leaq (%rbp, 1), %rax
    imulq %r12, %rax
    addq %rbp, %rax
    leaq (%r13, %rax, 8), %rax

    leaq (%rbp, 1), %rdx
    imulq %rbx, %rdx
    leaq (%r14, %rdx, 8), %rdx

.ktail:
    movsd (%rax), %xmm5
    movsd (%rdx, %r8, 8), %xmm4
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm0

    leaq (%rax, %r12, 8), %rax
    leaq (%rdx, %rbx, 8), %rdx

    decq %r9
    jnz  .ktail

.scale_tail:
    movsd (%rsp), %xmm6
    mulsd %xmm6, %xmm0
    movsd %xmm0, (%rsi, %r8, 8)

    incq %r8
    jmp  .tail_loop

.next_row:
    incl %ebp
    jmp  .outer

.finish:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size trmm, .-trmm
