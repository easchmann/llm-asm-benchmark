    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Returns result in xmm0

    # Initialize 4-lane accumulator to zero
    vxorpd %xmm0, %xmm0, %ymm0

    movq %rsi, %rax            # rax = pointer to x

    # Main loop: process 4 doubles per iteration
    movq %rdi, %rcx
    shrq $2, %rcx              # rcx = n / 4

    .align 16
.Lmain_loop:
    vmovupd (%rax), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    decq    %rcx
    jne     .Lmain_loop

    # Remainder: process (n % 4) remaining elements
    movq %rdi, %rcx
    andq $3, %rcx              # rcx = n & 3

.Lremainder_loop:
    jz .Lhsum
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %ymm0, %ymm0
    addq    $8, %rax
    decq    %rcx
    jmp     .Lremainder_loop

.Lhsum:
    # Horizontal sum of ymm0 = [A, B, C, D] -> A+B+C+D
    vextractf128 $1, %ymm0, %ymm1
    vaddpd       %ymm1, %ymm0, %ymm0       # lower 128: [A+C, B+D]

    vextractf128 $0, %ymm0, %xmm0          # xmm0 = [A+C, B+D]
    movhpd       %xmm0, %xmm1             # xmm1 = [B+D, B+D]
    addpd        %xmm1, %xmm0             # xmm0[0] = A+B+C+D

    # Final square root
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

    .size nrm2, .-nrm2
