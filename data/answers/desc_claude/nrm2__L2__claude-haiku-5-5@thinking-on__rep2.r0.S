    .text
    .globl nrm2
    .type  nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n (n >= 1), rsi = x
#   returns sqrt(sum x[i]^2) in xmm0

nrm2:
    xorpd   %xmm0, %xmm0            # acc0 = 0
    xorpd   %xmm1, %xmm1            # acc1 = 0
    movq    %rdi, %rcx              # rcx = n
    xorl    %eax, %eax              # rax = i = 0

    movq    %rcx, %rdx
    shrq    $2, %rdx                # rdx = n / 4 (blocks of 4)
    jz      2f

1:  # main loop: 4 elements per iteration
    movupd  (%rsi,%rax,8), %xmm2
    movupd  16(%rsi,%rax,8), %xmm3
    mulpd   %xmm2, %xmm2
    mulpd   %xmm3, %xmm3
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm1
    addq    $4, %rax
    decq    %rdx
    jnz     1b

2:  # combine the two packed accumulators
    addpd   %xmm1, %xmm0

    movq    %rcx, %rdx
    andq    $3, %rdx                # rdx = n % 4
    jz      4f

3:  # scalar tail
    movsd   (%rsi,%rax,8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rax
    decq    %rdx
    jnz     3b

4:  # horizontal sum of the two lanes of xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    sqrtsd  %xmm0, %xmm0
    ret

    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
