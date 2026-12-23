    .text
    .globl dot
    .type dot, @function

dot:
    movq %rdi, %rcx           # rcx = n
    # rsi = x, rdx = y (caller-saved, safe to modify)

    vpxorq ymm0, ymm0, ymm0
    vpxorq ymm1, ymm1, ymm1
    vpxorq ymm2, ymm2, ymm2
    vpxorq ymm3, ymm3, ymm3

    # Main loop: process 16 doubles per iteration
    cmpq $16, %rcx
    jl  .Ltail4

.Lmain:
    vmulpd   0(%rsi),   0(%rdx), ymm4
    vaddpd   ymm4, ymm0, ymm0
    vmulpd   32(%rsi),  32(%rdx), ymm4
    vaddpd   ymm4, ymm1, ymm1
    vmulpd   64(%rsi),  64(%rdx), ymm4
    vaddpd   ymm4, ymm2, ymm2
    vmulpd   96(%rsi),  96(%rdx), ymm4
    vaddpd   ymm4, ymm3, ymm3
    addq     $128, %rsi
    addq     $128, %rdx
    subq     $16, %rcx
    cmpq     $16, %rcx
    jge      .Lmain

.Ltail4:
    # Handle remaining 4-15 elements in groups of 4
    cmpq $4, %rcx
    jl  .Lscalar

.Ltail4_loop:
    vmulpd   0(%rsi), 0(%rdx), ymm4
    vaddpd   ymm4, ymm0, ymm0
    addq     $32, %rsi
    addq     $32, %rdx
    subq     $4, %rcx
    cmpq     $4, %rcx
    jge      .Ltail4_loop

.Lscalar:
    # Handle remaining 1-3 elements scalar
    cmpq $1, %rcx
    jl  .Lhsum

.Lscalar_loop:
    vmulsd   0(%rsi), 0(%rdx), %xmm4
    addsd    %xmm4, %xmm0
    addq     $8, %rsi
    addq     $8, %rdx
    decq     %rcx
    cmpq     $1, %rcx
    jge      .Lscalar_loop

.Lhsum:
    # Horizontal sum: reduce 4 YMM accumulators to a single double
    vaddpd   ymm1, ymm0, ymm0
    vaddpd   ymm2, ymm1, ymm1
    vaddpd   ymm3, ymm2, ymm2
    # ymm2 = element-wise sum of all four accumulators
    # Add high 128 bits to low 128 bits
    vextractf128 $1, ymm2, xmm3
    vaddpd   %xmm3, %xmm2, %xmm2
    # xmm2 = [a, b], answer is a + b
    # Horizontal sum of two doubles
    vunpckhpd %xmm2, %xmm2, %xmm3   # xmm3 = [b, b]
    addsd    %xmm3, %xmm2            # xmm2[0] = a + b
    movapd   %xmm2, %xmm0            # return in xmm0

    ret

    .size dot, .-dot
