# double nrm2(long n, const double *x)
#
# Computes sqrt(sum_{i=0}^{n-1} x[i]^2).
#
# System V ABI: n in %rdi, x in %rsi, result returned in %xmm0.
# Uses only SSE2 (baseline for x86-64), so it runs on any x86-64 CPU.
# No external function calls: the square root is done with sqrtsd.

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # Four independent 2-lane accumulators to hide FP add latency.
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    # Main loop: process 8 doubles per iteration.
    mov     %rdi, %rax
    shr     $3, %rax              # number of full 8-element blocks
    jz      .Ltail
.Lloop8:
    movupd  (%rsi), %xmm4
    movupd  16(%rsi), %xmm5
    movupd  32(%rsi), %xmm6
    movupd  48(%rsi), %xmm7
    mulpd   %xmm4, %xmm4          # square each lane
    mulpd   %xmm5, %xmm5
    mulpd   %xmm6, %xmm6
    mulpd   %xmm7, %xmm7
    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm1
    addpd   %xmm6, %xmm2
    addpd   %xmm7, %xmm3
    add     $64, %rsi
    dec     %rax
    jnz     .Lloop8

.Ltail:
    mov     %rdi, %rax
    and     $7, %rax              # remaining elements: 0..7
    jz      .Lreduce

    # Process remaining elements two at a time.
    mov     %rax, %rcx
    shr     $1, %rcx              # number of leftover pairs
    jz      .Llast_one
.Lloop2:
    movupd  (%rsi), %xmm4
    mulpd   %xmm4, %xmm4
    addpd   %xmm4, %xmm0
    add     $16, %rsi
    dec     %rcx
    jnz     .Lloop2

.Llast_one:
    # Possibly one final odd element.
    test    $1, %rax
    jz      .Lreduce
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0

.Lreduce:
    # Combine the four accumulators.
    addpd   %xmm1, %xmm0
    addpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    # Add high lane to low lane.
    movapd  %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1         # xmm1[0] = high lane of sum
    addsd   %xmm1, %xmm0
    # Euclidean norm: sqrt of the total.
    sqrtsd  %xmm0, %xmm0
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
