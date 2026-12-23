#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
#
#   C(i,j) = beta * C(i,j) + alpha * sum_k A(i,k)*A(j,k),  for j <= i
#
# System V AMD64 ABI:
#   n -> rdi, m -> rsi, alpha -> xmm0, beta -> xmm1, C -> rdx, A -> rcx
#
# Registers during the loops:
#   r9  = pointer to row i of C      (advanced by 8*n)
#   r8  = pointer to row i of A      (advanced by 8*m)
#   r10 = pointer to row j of A      (reset to A for every i)
#   r11 = j,  rax = k,  rdx = i (C base pointer freed after entry)
#   rbx = m & -4 (vector length), callee-saved
#   ymm2 = dot-product accumulator, ymm3 = temporary
#   xmm0 = alpha, xmm1 = beta (kept untouched)
#

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4,,15
syrk:
        pushq   %rbx

        movq    %rdx, %r9               # C row pointer
        movq    %rcx, %r8               # A row i pointer = A
        movq    %rsi, %rbx
        andq    $-4, %rbx               # vector part length (multiple of 4)
        xorl    %edx, %edx              # i = 0

        .p2align 4
.Li:                                    # ---- for i = 0 .. n-1
        movq    %rcx, %r10              # row j pointer = A
        xorl    %r11d, %r11d            # j = 0

        .p2align 4
.Lj:                                    # ---- for j = 0 .. i
        vpxor   %ymm2, %ymm2, %ymm2     # acc = 0
        xorl    %eax, %eax              # k = 0
        testq   %rbx, %rbx
        je      .Lscalar

        .p2align 4
.Lkvec:                                 # ---- k += 4 (vector dot product)
        vmovupd (%r8,%rax,8), %ymm3
        vmulpd  (%r10,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lkvec

.Lscalar:                               # ---- scalar tail k = rbx .. m-1
        cmpq    %rsi, %rax
        jae     .Lreduce
.Lksc:
        vmovsd  (%r8,%rax,8), %xmm3
        vmulsd  (%r10,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $1, %rax
        cmpq    %rsi, %rax
        jb      .Lksc

.Lreduce:                               # ---- horizontal sum into xmm2 lane 0
        vextractf128 $1, %ymm2, %xmm3   # xmm3 = [a2, a3]
        vaddpd  %xmm3, %xmm2, %xmm2     # xmm2 = [a0+a2, a1+a3]
        vunpckhpd %xmm2, %xmm2, %xmm3   # xmm3 = [a1+a3, ...]
        vaddsd  %xmm3, %xmm2, %xmm2     # xmm2 = [a0+a1+a2+a3]

        vmulsd  %xmm0, %xmm2, %xmm2     # alpha * d
        vmovsd  (%r9,%r11,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3     # beta * C(i,j)
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9,%r11,8)     # store C(i,j)

        leaq    (%r10,%rsi,8), %r10     # advance row j pointer by m
        addq    $1, %r11
        cmpq    %rdx, %r11
        jbe     .Lj                     # while j <= i

        leaq    (%r9,%rdi,8), %r9       # next C row
        leaq    (%r8,%rsi,8), %r8       # next A row i
        addq    $1, %rdx
        cmpq    %rdi, %rdx
        jb      .Li                     # while i < n

        vzeroupper
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
