    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n (long)
    # rsi = pointer to double array x

    # Save original n in rdx, compute n//8 count
    movq    %rdi, %rdx          # rdx = n
    movq    %rdi, %rax          # rax = n
    andq    $-8, %rax           # rax = n & ~7 = full vector elements
    xorl    %ecx, %ecx          # rcx = 0 (vector index/counter)

    # Zero ymm0 accumulator (8 doubles)
    vxorpd  %ymm0, %ymm0, %ymm0

    # Check if vector loop needed
    testq   %rax, %rax
    jz      .L_tail_setup       # if n < 8 or n==0 (but n>=1), skip vector loop

    # Main vector loop: process 8 doubles per iteration
.L_vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1   # load 8 doubles
    vmulpd  %ymm1, %ymm1, %ymm1    # square each
    vaddpd  %ymm0, %ymm1, %ymm0    # accumulate
    addq    $8, %rcx
    cmpq    %rax, %rcx
    jne     .L_vector_loop

    # Reduce ymm0 -> scalar sum in xmm0
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits
    vaddpd  %xmm0, %xmm1, %xmm0   # add two 128-bit halves
    vpermilpd $0b01, %xmm0, %xmm1 # swap double lanes
    vaddsd  %xmm0, %xmm1, %xmm0   # add the two doubles -> xmm0[0] = sum

    # Tail setup: rdx = n % 8
.L_tail_setup:
    movq    %rdi, %rdx
    andq    $7, %rdx              # rdx = n % 8
    jz      .L_sqrt               # if tail==0, go to sqrt

    # rcx already points to first tail element (end of vector loop)
    # (if vector loop ran, rcx == n - tail; if not, rcx == 0)

.L_tail_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1  # load one double
    vmulsd  %xmm1, %xmm1, %xmm1   # square
    vaddsd  %xmm0, %xmm1, %xmm0   # add to accumulator
    incq    %rcx
    decq    %rdx
    jnz     .L_tail_loop

.L_sqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0   # sqrt
    ret
    .size nrm2, .-nrm2
