.section .text
.align 16
.globl nrm2
.type nrm2, @function
nrm2:
    # Clear the 256-bit accumulator (4 doubles)
    vxorpd  %ymm0, %ymm0, %ymm0

    # Compute vector loop bound: largest multiple of 4 <= n
    mov     %rdi, %rax
    and     $-4, %rax               # rax = n & -4

    # Vector loop index in rcx (elements processed)
    xor     %rcx, %rcx

.Lvector_loop:
    cmp     %rax, %rcx
    jge     .Lvector_done

    # Load 4 doubles (unaligned)
    vmovupd (%rsi, %rcx, 8), %ymm1
    # Square them
    vmulpd  %ymm1, %ymm1, %ymm1
    # Accumulate
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %rcx
    jmp     .Lvector_loop

.Lvector_done:
    # Horizontal reduction of ymm0 -> scalar in low lane of xmm0
    # Add high 128 bits to low 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    # Add adjacent pairs in the low 128 bits
    vhaddpd      %xmm0, %xmm0, %xmm0
    # xmm0[63:0] now holds the full sum of squares

    # Scalar remainder loop: rcx already equals rax (multiple of 4)
.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Lscalar_done

    movsd   (%rsi, %rcx, 8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .Lscalar_loop

.Lscalar_done:
    # Square root of the accumulated sum
    vsqrtsd %xmm0, %xmm0, %xmm0

    # Clean up upper YMM state for ABI compliance
    vzeroupper
    ret

.size nrm2, .-nrm2
