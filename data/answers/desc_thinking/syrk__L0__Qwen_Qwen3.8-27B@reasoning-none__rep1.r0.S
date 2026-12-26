    .text
    .globl syrk
    .type syrk, @function

syrk:
    movq  %rdi, %r9          # r9 = n
    movq  %rsi, %r10         # r10 = m
    movsd %xmm0, -8(%rsp)    # alpha
    movsd %xmm1, -16(%rsp)   # beta
    movq  %rdx, %r11         # r11 = C
    movq  %r8,  %r12         # r12 = A
    xorq  %r13, %r13         # i = 0

.syrk_i:
    cmpq  %r9, %r13
    jge   .syrk_done

    # c_row = C + i * n * 8
    movq  %r13, %rax
    imulq %r9, %rax
    leaq  (%r11, %rax, 8), %r14

    # a_row = A + i * m * 8
    movq  %r13, %rax
    imulq %r10, %rax
    leaq  (%r12, %rax, 8), %r15

    # Phase 1: C[i][0..i] *= beta
    xorq  %r16, %r16
.syrk_beta:
    cmpq  %r13, %r16
    ja    .syrk_phase2
    leaq  (%r14, %r16, 8), %r17
    movsd (%r17), %xmm3
    mulsd -16(%rsp), %xmm3
    movsd %xmm3, (%r17)
    incq  %r16
    jmp   .syrk_beta

.syrk_phase2:
    xorq  %r17, %r17
.syrk_k:
    cmpq  %r10, %r17
    jge   .syrk_next_i
    leaq  (%r15, %r17, 8), %r18
    movsd (%r18), %xmm3
    xorq  %r16, %r16
.syrk_j:
    cmpq  %r13, %r16
    ja    .syrk_next_k
    movq  %r16, %rax
    imulq %r10, %rax
    leaq  (%r12, %rax, 8), %r19
    addq  %r17, %r19
    movsd (%r19), %xmm4
    mulsd %xmm4, %xmm3
    mulsd -8(%rsp), %xmm3
    leaq  (%r14, %r16, 8), %r20
    addsd (%r20), %xmm3
    movsd %xmm3, (%r20)
    incq  %r16
    jmp   .syrk_j
.syrk_next_k:
    incq  %r17
    jmp   .syrk_k
.syrk_next_i:
    incq  %r13
    jmp   .syrk_i
.syrk_done:
    ret
