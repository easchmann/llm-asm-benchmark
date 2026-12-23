    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    // Arguments:
    // %rdi: n (long)
    // %rsi: x (const double *)

    cmpq    $32, %rdi
    jl      .Lsimple_loop

    // ====================================================================
    // Vectorized loop processing 16 doubles (4 * 4 doubles = 128 bytes) at a time.
    // ====================================================================

.Lvector_setup:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    
    movq    %rdi, %rcx
    
.Lvector_loop:
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm6
    vmulpd  %ymm6, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm7
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi
    subq    $16, %rcx
    
    cmpq    $16, %rcx
    jge     .Lvector_loop

.Lvector_cleanup:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    cmpq    $4, %rcx
    jl      .Lvector_final_sum

.Lvector_tail_loop:
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    
    addq    $32, %rsi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lvector_tail_loop

.Lvector_final_sum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    testq   %rcx, %rcx
    jz      .Lsq_final
    jmp     .Lsimple_scalar_loop

    // ====================================================================
    // Simple loop for small n or scalar tail.
    // ====================================================================
.Lsimple_loop:
    movq    %rdi, %rcx          // <-- FIX: initialize rcx = n
    xorpd   %xmm0, %xmm0
.Lsimple_scalar_loop:
    cmpq    $1, %rcx
    jl      .Lsq_final

    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    
    addq    $8, %rsi
    subq    $1, %rcx
    jmp     .Lsimple_scalar_loop

.Lsq_final:
    sqrtsd  %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
