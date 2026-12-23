# x86-64 Linux, System V ABI
# long cholesky(long n, double *A)

    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    pushq   %rbp
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        # r14 = n
    movq    %rsi, %r15        # r15 = A
    xorps   %xmm5, %xmm5      # xmm5 = 0.0
    xorq    %r12, %r12        # r12 = j

.Louter:
    cmpq    %r14, %r12
    jge     .Lret0

    # d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2
    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    0(,%rax,8), %rax
    leaq    0(,%r12,8), %rbx
    addq    %rbx, %rax
    addq    %r15, %rax
    movsd   (%rax), %xmm0

    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    0(,%rax,8), %rax      # rax = j*n*8
    movsd   %xmm5, %xmm1          # xmm1 = sum
    xorq    %r11, %r11

.Lsj:
    cmpq    %r12, %r11
    jge     .Ld
    leaq    0(,%r11,8), %rbx
    addq    %rax, %rbx
    addq    %r15, %rbx
    movsd   (%rbx), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    incq    %r11
    jmp     .Lsj

.Ld:
    subsd   %xmm1, %xmm0
    ucomisd %xmm5, %xmm0
    jae     .Lsq
    leaq    1(%r12), %rax
    jmp     .Lrv

.Lsq:
    sqrtsd  %xmm0, %xmm0
    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    0(,%rax,8), %rax
    leaq    0(,%r12,8), %rbx
    addq    %rbx, %rax
    addq    %r15, %rax
    movsd   %xmm0, (%rax)
    movsd   %xmm0, %xmm3

    movq    %r14, %r10
    imulq   %r12, %r10
    leaq    0(,%r10,8), %r10      # r10 = j*n*8

    leaq    1(%r12), %r13

.Linner_i:
    cmpq    %r14, %r13
    jge     .Lnext_j

    movq    %r14, %rax
    imulq   %r13, %rax
    leaq    0(,%rax,8), %rax      # rax = i*n*8

    leaq    0(,%r12,8), %rbx
    addq    %rax, %rbx
    addq    %r15, %rbx
    movsd   (%rbx), %xmm4

    movsd   %xmm5, %xmm1          # sum = 0
    xorq    %r11, %r11            # k = 0

.Lik:
    cmpq    %r12, %r11
    jge     .Lupd
    # A[i][k]
    leaq    0(,%r11,8), %rbx
    addq    %rax, %rbx
    addq    %r15, %rbx
    movsd   (%rbx), %xmm2
    # A[j][k]
    leaq    0(,%r11,8), %rbx
    addq    %r10, %rbx
    addq    %r15, %rbx
    movsd   (%rbx), %xmm6
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1
    incq    %r11
    jmp     .Lik

.Lupd:
    # A[i][j] = (A[i][j] - sum) / sqrt(d)
    subsd   %xmm1, %xmm4
    divsd   %xmm3, %xmm4
    leaq    0(,%r12,8), %rbx
    addq    %rax, %rbx
    addq    %r15, %rbx
    movsd   %xmm4, (%rbx)

    incq    %r13
    jmp     .Linner_i

.Lnext_j:
    incq    %r12
    jmp     .Louter

.Lret0:
    xorl    %eax, %eax
    jmp     .Lepilogue

.Lrv:
    movq    %rax, %rdx    # rdx is irrelevant, rax has return value
    # Actually return value should be in rax (or rdx for 64-bit? No, rax for int return)
    # The return value is in %rax already. Let's just go to epilogue.
    jmp     .Lepilogue

.Lepilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %rbp
    ret

    .size cholesky, . - cholesky
