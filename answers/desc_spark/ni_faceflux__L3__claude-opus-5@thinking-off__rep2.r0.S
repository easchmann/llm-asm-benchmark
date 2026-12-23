    .text
    .globl ni_faceflux
    .type ni_faceflux,@function

.macro SIDESTATE SRC, UO, FO, CSO
    movsd   \SRC+0(%rbp), %xmm0
    movsd   \SRC+8(%rbp), %xmm1
    movsd   \SRC+16(%rbp), %xmm2
    movsd   \SRC+24(%rbp), %xmm3
    movsd   \SRC+32(%rbp), %xmm4
    movsd   \SRC+40(%rbp), %xmm5
    movsd   \SRC+48(%rbp), %xmm6
    movapd  %xmm5, %xmm7
    mulsd   %xmm4, %xmm7
    divsd   %xmm0, %xmm7
    sqrtsd  %xmm7, %xmm7
    movsd   %xmm7, \CSO(%rbp)
    movsd   %xmm0, \UO+0(%rbp)
    movapd  %xmm0, %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm8, \UO+8(%rbp)
    movapd  %xmm0, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, \UO+16(%rbp)
    movapd  %xmm0, %xmm10
    mulsd   %xmm3, %xmm10
    movsd   %xmm10, \UO+24(%rbp)
    movapd  %xmm1, %xmm11
    mulsd   %xmm11, %xmm11
    movapd  %xmm2, %xmm12
    mulsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm11
    movapd  %xmm3, %xmm12
    mulsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm11
    mulsd   CHALF(%rip), %xmm11
    mulsd   %xmm0, %xmm11
    addsd   %xmm6, %xmm11
    movsd   %xmm11, \UO+32(%rbp)
    movapd  %xmm8, %xmm13
    movsd   %xmm13, \FO+0(%rbp)
    mulsd   %xmm1, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm8, \FO+8(%rbp)
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, \FO+16(%rbp)
    mulsd   %xmm1, %xmm10
    movsd   %xmm10, \FO+24(%rbp)
    movapd  %xmm11, %xmm14
    addsd   %xmm4, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm14, \FO+32(%rbp)
.endm
