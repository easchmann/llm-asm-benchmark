    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Arguments:
    # rdi: n (long)
    # rsi: x (const double *)

    # Zero out accumulator
    vxorpd  %xmm0, %xmm0, %xmm0

    # Handle n <= 0 (though per requirements n >= 1)
    testq   %rdi, %rdi
    jle     .L_done_scalar

    # Vector setup: 4 accumulators for partial sums
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    cmpq    $4, %rdi
    jl      .L_vec_done

.L_vec_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2

    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $8, %rdi
    jge     .L_vec_loop4

    cmpq    $4, %rdi
    jl      .L_vec_reduce2
.L_vec_loop4:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3

    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jl      .L_vec_reduce2

    jmp     .L_vec_loop

.L_vec_reduce2:
    # Reduce ymm2 and ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

.L_vec_reduce:
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

.L_vec_done:
    # Handle remaining elements (< 4) with scalar ops
    testq   %rdi, %rdi
    jle     .L_sqrts

.L_scalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    addq    $8, %rsi
    decq    %rdi
    jne     .L_scalar_loop

.L_sqrts:
    vsqrtsd %xmm0, %xmm0, %xmm0
.L_done_scalar:
    ret

    .section .note.GNU-stack,"",@progbits
