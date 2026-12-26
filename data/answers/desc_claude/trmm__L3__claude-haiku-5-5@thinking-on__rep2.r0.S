# void trmm(long m, long n, double alpha, const double *A, double *B)
# B := alpha * (A^T * B), A unit lower triangular (diagonal assumed 1,
# strictly-upper entries of A^T come from A's strictly-lower part).
#
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

    .text
    .globl trmm
    .type  trmm, @function

trmm:
    push %r12
    push %r13
    push %r14
    push %r15

    unpcklpd %xmm0, %xmm0          # xmm0 = [alpha, alpha]

    mov  %rsi, %r8
    shl  $3, %r8                   # r8  = row stride of B in bytes (n*8)
    mov  %rdi, %r13
    shl  $3, %r13                  # r13 = row stride of A in bytes (m*8)

    xor  %r9, %r9                  # i = 0
.Lrow:
    cmp  %rdi, %r9
    jge  .Ldone

    mov  %r9, %rax
    imul %r8, %rax
    lea  (%rcx,%rax), %r10         # r10 = &B[i][0]

    lea  1(%r9), %r11              # k = i + 1
    mov  %r11, %rax
    imul %rdi, %rax
    add  %r9, %rax
    lea  (%rdx,%rax,8), %r12       # r12 = &A[k][i]

    mov  %r11, %rax
    imul %r8, %rax
    lea  (%rcx,%rax), %r14         # r14 = &B[k][0]

.Lk:
    cmp  %rdi, %r11
    jge  .Lscale

    movsd (%r12), %xmm1
    unpcklpd %xmm1, %xmm1          # xmm1 = [a, a], a = A[k][i]

    xor  %r15, %r15                # j = 0
.Lj2:
    lea  2(%r15), %rax
    cmp  %rsi, %rax
    jg   .Lj1
    movupd (%r14,%r15,8), %xmm2    # B[k][j..j+1]
    mulpd  %xmm1, %xmm2
    movupd (%r10,%r15,8), %xmm3    # B[i][j..j+1]
    addpd  %xmm2, %xmm3
    movupd %xmm3, (%r10,%r15,8)
    add  $2, %r15
    jmp  .Lj2
.Lj1:
    cmp  %rsi, %r15
    jge  .Lknext
    movsd (%r14,%r15,8), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  (%r10,%r15,8), %xmm2
    movsd  %xmm2, (%r10,%r15,8)

.Lknext:
    add  %r13, %r12                # next row of A (same column i)
    add  %r8,  %r14                # next row of B
    inc  %r11
    jmp  .Lk

.Lscale:
    xor  %r15, %r15
.Ls2:
    lea  2(%r15), %rax
    cmp  %rsi, %rax
    jg   .Ls1
    movupd (%r10,%r15,8), %xmm2
    mulpd  %xmm0, %xmm2
    movupd %xmm2, (%r10,%r15,8)
    add  $2, %r15
    jmp  .Ls2
.Ls1:
    cmp  %rsi, %r15
    jge  .Lnexti
    movsd (%r10,%r15,8), %xmm2
    mulsd  %xmm0, %xmm2
    movsd  %xmm2, (%r10,%r15,8)

.Lnexti:
    inc  %r9
    jmp  .Lrow

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
