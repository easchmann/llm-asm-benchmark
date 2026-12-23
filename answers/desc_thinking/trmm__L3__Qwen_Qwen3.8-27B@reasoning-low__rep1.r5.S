.code64
.text
.globl trmm
.type trmm, @function

trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    # Computes: B = alpha * A^T * B
    # B_new[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12      # r12 = m
    movq %rsi, %rbx      # rbx = n
    movq %rdx, %r13      # r13 = A
    movq %rcx, %r14      # r14 = B

    subq $16, %rsp
    movsd %xmm0, (%rsp)  # save alpha

    xorl %ebp, %ebp      # i = 0

.Louter:
    cmpl %ebp, %r12d     # i >= m?
    jge  .Ldone

    # r15 = &B[i][0] = B + i*n*8
    movq %rbp, %rax
    imulq %rbx, %rax
    leaq (%r14, %rax, 8), %r15

    # r9 = m - 1 - i (number of k iterations in the sum)
    movq %r12, %r9
    subq %rbp, %r9
    decq %r9

    # r8 = n/4 (number of 4-element groups)
    movq %rbx, %r8
    shrq $2, %r8

    xorl %r11d, %r11d    # group index = 0

.Lcol4:
    cmpl %r11d, %r8d     # group >= n/4?
    jge  .Ltail

    # rdx = &B[i][group*4]
    leaq (%r15, %r11, 32), %rdx
    vmovupd (%rdx), %ymm0   # accumulator = B[i][group*4 .. group*4+3]

    testq %r9, %r9
    jz   .Lscale_vec

    movq %r9, %rcx         # k loop counter

    # rax = &A[(i+1)][i]
    leaq 1(%rbp), %rax
    imulq %r12, %rax       # (i+1)*m
    addq %rbp, %rax        # (i+1)*m + i
    leaq (%r13, %rax, 8), %rax

    # r10 = &B[(i+1)][group*4]
    leaq 1(%rbp), %r10
    imulq %rbx, %r10       # (i+1)*n
    leaq (%r14, %r10, 8), %r10
    leaq (%r10, %r11, 32), %r10

.Lkloop:
    vbroadcastsd (%rax), %ymm1
    vmovupd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0

    leaq (%rax, %r12, 8), %rax
    leaq (%r10, %rbx, 8), %r10

    decq %rcx
    jnz  .Lkloop

.Lscale_vec:
    vbroadcastsd (%rsp), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rdx)

    incl %r11d
    jmp  .Lcol4

.Ltail:
    # r8 = (n/4)*4 = first tail column
    movq %rbx, %r8
    shrq $2, %r8
    shlq $2, %r8

.Ltail_loop:
    cmpq %rbx, %r8
    jge  .Lnext_row

    # Load B[i][r8]
    movsd (%r15, %r8, 8), %xmm0

    testq %r9, %r9
    jz   .Lscale_tail

    movq %r9, %rcx

    # rax = &A[(i+1)][i]
    leaq 1(%rbp), %rax
    imulq %r12, %rax
    addq %rbp, %rax
    leaq (%r13, %rax, 8), %rax

    # r10 = &B[(i+1)][r8]
    leaq 1(%rbp), %r10
    imulq %rbx, %r10
    leaq (%r14, %r10, 8), %r10
    leaq (%r10, %r8, 8), %r10

.Lktail:
    movsd (%rax), %xmm1
    movsd (%r10), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    leaq (%rax, %r12, 8), %rax
    leaq (%r10, %rbx, 8), %r10

    decq %rcx
    jnz  .Lktail

.Lscale_tail:
    movsd (%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r15, %r8, 8)

    incq %r8
    jmp  .Ltail_loop

.Lnext_row:
    incl %ebp
    jmp  .Louter

.Ldone:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size trmm, .-trmm
