# double nrm2(long n, const double *x)
# n in rdi (>= 1), x in rsi; result in xmm0.
# AVX + FMA3, no AVX-512, no calls.

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    push    %rbx
    push    %rbp

    mov     %rsi, %rbx          # rbx = x
    mov     %rdi, %rax
    mov     %rax, %rbp
    shr     $2, %rbp            # rbp = blocks = n >> 2
    and     $3, %eax            # eax = tail = n & 3

    # zero accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm5, %xmm5, %xmm5     # scalar tail accumulator

    # main vector loop: 4 doubles per iteration
    # Each accumulator gets the block's sum of squares exactly once,
    # so a separate load (temp register) is needed per FMA.
    test    %rbp, %rbp
    je      .Ltail
.Lvec_loop:
    vmovupd     (%rbx), %ymm4
    vfmadd231pd %ymm4, %ymm4, %ymm0
    vmovupd     (%rbx), %ymm5
    vfmadd231pd %ymm5, %ymm5, %ymm1
    vmovupd     (%rbx), %ymm6
    vfmadd231pd %ymm6, %ymm6, %ymm2
    vmovupd     (%rbx), %ymm7
    vfmadd231pd %ymm7, %ymm7, %ymm3
    add     $32, %rbx
    dec     %rbp
    jne     .Lvec_loop

.Ltail:
    # scalar remainder loop: tail elements (0..3)
    test    %eax, %eax
    je      .Lreduce
.Ltail_loop:
    vmovsd      (%rbx), %xmm4
    vfmadd231sd %xmm4, %xmm4, %xmm5
    add     $8, %rbx
    dec     %eax
    jne     .Ltail_loop

.Lreduce:
    # collapse the four YMM accumulators
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm2, %ymm0, %ymm0
    vaddpd      %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0     # two partial sums in lanes
    vpermilpd   $1, %xmm0, %xmm1        # high double into low lane
    vaddsd      %xmm1, %xmm0, %xmm0
    # add scalar tail sum
    vaddsd      %xmm5, %xmm0, %xmm0
    # square root
    vsqrtsd     %xmm0, %xmm0, %xmm0

    vzeroupper
    pop     %rbp
    pop     %rbx
    ret
.Lend:
    .size   nrm2, .Lend - nrm2

    .section .note.GNU-stack,"",@progbits
