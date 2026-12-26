/* double nrm2(long n, const double *x)
 * Returns sqrt(sum_{i=0}^{n-1} x[i]^2).
 * System V AMD64 ABI: n in %rdi, x in %rsi, result in %xmm0.
 * Uses SSE2 only. Four packed accumulators process 8 elements per
 * iteration, then a scalar loop handles the remaining 0..7 elements.
 */

    .text
    .globl nrm2
    .type  nrm2, @function
nrm2:
    xorpd   %xmm0, %xmm0           # acc0
    xorpd   %xmm1, %xmm1           # acc1
    xorpd   %xmm2, %xmm2           # acc2
    xorpd   %xmm3, %xmm3           # acc3

    xorq    %rax, %rax             # i = 0
    movq    %rdi, %rdx
    andq    $-8, %rdx              # rdx = n rounded down to multiple of 8

.Lmain:
    cmpq    %rdx, %rax
    jge     .Ltail_check
    movupd  (%rsi,%rax,8), %xmm4
    movupd  16(%rsi,%rax,8), %xmm5
    movupd  32(%rsi,%rax,8), %xmm6
    movupd  48(%rsi,%rax,8), %xmm7
    mulpd   %xmm4, %xmm4
    mulpd   %xmm5, %xmm5
    mulpd   %xmm6, %xmm6
    mulpd   %xmm7, %xmm7
    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm1
    addpd   %xmm6, %xmm2
    addpd   %xmm7, %xmm3
    addq    $8, %rax
    jmp     .Lmain

.Ltail_check:
    cmpq    %rdi, %rax
    jge     .Lreduce

.Ltail:
    movsd   (%rsi,%rax,8), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail

.Lreduce:
    addpd   %xmm1, %xmm0           # combine accumulators
    addpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1          # xmm1[0] = high lane of xmm0
    addsd   %xmm1, %xmm0           # xmm0[0] = total sum of squares
    sqrtsd  %xmm0, %xmm0
    ret

    .size  nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
