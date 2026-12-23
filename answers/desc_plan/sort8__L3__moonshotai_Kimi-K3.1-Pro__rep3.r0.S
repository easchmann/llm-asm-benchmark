    .text

# Sort one four-lane vector through one bitonic-network stage.
#   \reg    : vector being updated
#   \perm   : VPERMQ immediate selecting the partner lanes
#   \select : VPBLENDD mask selecting maxima from YMM5
# YMM2-YMM5 are scratch.
    .macro CE_STAGE reg, perm, select
    vpermq      $\perm, \reg, %ymm2
    vpcmpgtq    %ymm2, \reg, %ymm3
    vpblendvb   %ymm3, %ymm2, \reg, %ymm4
    vpblendvb   %ymm3, \reg, %ymm2, %ymm5
    vpblendd    $\select, %ymm5, %ymm4, \reg
    .endm

    .globl sort8
    .type sort8, @function
sort8:
    cmpq        $8, %rdi
    jl          .Ldone

    movq        %rdi, %rcx
    shrq        $3, %rcx

    .p2align 4
.Lgroup_loop:
    vmovdqu     (%rsi), %ymm0
    vmovdqu     32(%rsi), %ymm1

    # Sort elements 0-3 into ascending order.
    CE_STAGE    %ymm0, 0xb1, 0x3c
    CE_STAGE    %ymm0, 0x4e, 0xf0
    CE_STAGE    %ymm0, 0xb1, 0xcc

    # Sort elements 4-7 into ascending order.
    CE_STAGE    %ymm1, 0xb1, 0x3c
    CE_STAGE    %ymm1, 0x4e, 0xf0
    CE_STAGE    %ymm1, 0xb1, 0xcc

    # Form an eight-element bitonic sequence, then perform its
    # distance-4 compare-exchanges between the two registers.
    vpermq      $0x1b, %ymm1, %ymm1
    vpcmpgtq    %ymm1, %ymm0, %ymm3
    vpblendvb   %ymm3, %ymm1, %ymm0, %ymm4
    vpblendvb   %ymm3, %ymm0, %ymm1, %ymm5
    vmovdqa     %ymm4, %ymm0
    vmovdqa     %ymm5, %ymm1

    # Complete the ascending bitonic merge in each half.
    CE_STAGE    %ymm0, 0x4e, 0xf0
    CE_STAGE    %ymm0, 0xb1, 0xcc
    CE_STAGE    %ymm1, 0x4e, 0xf0
    CE_STAGE    %ymm1, 0xb1, 0xcc

    vmovdqu     %ymm0, (%rsi)
    vmovdqu     %ymm1, 32(%rsi)

    addq        $64, %rsi
    decq        %rcx
    jnz         .Lgroup_loop

.Ldone:
    vzeroupper
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
