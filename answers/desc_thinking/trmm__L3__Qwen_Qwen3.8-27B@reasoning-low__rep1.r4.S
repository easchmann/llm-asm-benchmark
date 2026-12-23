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

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12      # r12 = m
    movq %rsi, %rbx      # rbx = n
    movq %rdx, %r13      # r13 = A base
    movq %rcx, %r14      # r14 = B base

    subq $16, %rsp
    movlpd %xmm0, (%rsp)

    xorl %ebp, %ebp      # i = 0

.outer:
    cmpl %ebp, %r12d
    jge  .finish

    # rsi = &B[i][0]
    movq %rbp, %rax
    imulq %rbx, %rax
    leaq (%r14, %rax, 8), %rsi

    # r15 = number of 4-double groups
    movq %rbx, %r15
    shrq $2, %r15

    # r8 = pointer to current 4-double group in row i
    movq %rsi, %r8

    xorl %ecx, %ecx      # group index = 0

.col4:
    cmpl %ecx, %r15d
    jge  .tail

    # Load B[i][group*4 .. group*4+3] into ymm0 as accumulator
    vmovupd (%r8), %ymm0

    # r9 = number of k iterations = m - 1 - i
    movq %r12, %r9
    subq %rbp, %r9
    decq %r9
    jz   .scale

    # a_ptr = &A[(i+1)*m + i]
    movq %rbp, %rax
    incq %rax
    imulq %r12, %rax
    addq %rbp, %rax
    leaq (%r13, %rax, 8), %rax

    # b_base = &B[(i+1)*0]
    movq %rbp, %rdx
    incq %rdx
    imulq %rbx, %rdx
    leaq (%r14, %rdx, 8), %rdx

    # Compute group byte offset = group * 32
    movq %rcx, %r10
    shlq $5, %r10

    # rdx = &B[i+1][group*4]
    leaq (%rdx, %r10), %rdx

.kloop:
    vbroadcastsd (%rax), %ymm5
    vmovupd (%rdx), %ymm4
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm0, %ymm4, %ymm0

    leaq (%rax, %r12, 8), %rax     # a_ptr += m*8
    leaq (%rdx, %rbx, 8), %rdx     # b_ptr += n*8

    decq %r9
    jnz  .kloop

.scale:
    vbroadcastsd (%rsp), %ymm6
    vmulpd %ymm0, %ymm6, %ymm0
    vmovupd %ymm0, (%r8)

    addq $32, %r8
    incl %ecx
    jmp  .col4

    # --- Scalar tail: remaining n % 4 columns ---
.tail:
    movq %r15, %r8
    shlq $2, %r8                    # r8 = first tail column index

.tail_loop:
    cmpq %rbx, %r8
    jge  .next_row

    # Load B[i][r8]
    movsd (%rsi, %r8, 8), %xmm0

    # k iterations
    movq %r12, %r9
    subq %rbp, %r9
    decq %r9
    jz   .scale_tail

    # a_ptr = &A[(i+1)*m + i]
    movq %rbp, %rax
    incq %rax
    imulq %r12, %rax
    addq %rbp, %rax
    leaq (%r13, %rax, 8), %rax

    # b_ptr = &B[i+1][r8]
    movq %rbp, %rdx
    incq %rdx
    imulq %rbx, %rdx
    leaq (%r14, %rdx, 8), %rdx
    leaq (%rdx, %r8, 8), %rdx

.ktail:
    movsd (%rax), %xmm5
    movsd (%rdx), %xmm4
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
