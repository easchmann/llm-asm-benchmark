    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # xmm0 used as vector accumulator (lower 128 bits for scalar part)
    vzeroall                    # clear all ymm registers (including ymm0)

    # Vector part: process 4 doubles at a time
    mov     %rdi, %rax
    and     $-4, %rax           # rax = n & ~3, number of vector elements (4 per iteration)
    xor     %rcx, %rcx          # i = 0

1:  # vector loop
    cmpq    %rax, %rcx
    jge     2f                   # if i >= n_vec, exit
    vmovupd (%rsi, %rcx, 8), %ymm1   # load x[i..i+3]
    vmulpd  %ymm1, %ymm1, %ymm1      # square them
    vaddpd  %ymm1, %ymm0, %ymm0      # accumulate
    addq    $4, %rcx
    jmp     1b

2:  # reduction: sum the 4 lanes of ymm0 into low lane of xmm0
    vextractf128 $1, %ymm0, %xmm1    # high 2 doubles
    vaddpd  %xmm1, %xmm0, %xmm0      # low + high (2 doubles)
    vpermilpd $1, %xmm0, %xmm1       # swap the two doubles
    vaddsd  %xmm1, %xmm0, %xmm0      # scalar result in low double

    # Scalar tail: process remaining i from rcx to n-1 (n - rcx elements)
3:  cmpq    %rdi, %rcx
    jge     4f
    vmovsd  (%rsi, %rcx, 8), %xmm1   # load x[i]
    vmulsd  %xmm1, %xmm1, %xmm1      # square it
    vaddsd  %xmm1, %xmm0, %xmm0      # accumulate
    inc     %rcx
    jmp     3b

4:  # compute square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
