    .text
    .p2align 4
    .globl dot
    .type dot, @function
dot:
    # YMM0 holds four independent partial sums.
    vxorpd      %ymm0, %ymm0, %ymm0

    # RCX = n / 4, R8 = n % 4.
    movq        %rdi, %rcx
    shrq        $2, %rcx
    movq        %rdi, %r8
    andq        $3, %r8

    testq       %rcx, %rcx
    jz          .Ldot_reduce

    .p2align 4
.Ldot_vector_loop:
    vmovupd     (%rsi), %ymm1
    vmovupd     (%rdx), %ymm2
    vmulpd      %ymm2, %ymm1, %ymm1
    vaddpd      %ymm1, %ymm0, %ymm0

    addq        $32, %rsi
    addq        $32, %rdx
    decq        %rcx
    jnz         .Ldot_vector_loop

.Ldot_reduce:
    # Sum lanes 0+2 and 1+3, then add those two sums.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vunpckhpd   %xmm0, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

    testq       %r8, %r8
    jz          .Ldot_done

    .p2align 4
.Ldot_tail_loop:
    vmovsd      (%rsi), %xmm2
    vmovsd      (%rdx), %xmm3
    vmulsd      %xmm3, %xmm2, %xmm2
    vaddsd      %xmm2, %xmm0, %xmm0

    addq        $8, %rsi
    addq        $8, %rdx
    decq        %r8
    jnz         .Ldot_tail_loop

.Ldot_done:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
