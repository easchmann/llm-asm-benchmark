        .text
        .globl heat3d
        .type heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %r8
        shlq    $3, %r8            # row bytes = n*8
        movq    %r8, %r9
        imulq   %rsi, %r9          # plane bytes = n*n*8
        movq    %r9, %rbp
        negq    %rbp               # -plane
        movq    %r8, %rax
        negq    %rax               # -row

        movabsq $0x3FC0000000000000, %r10
        vmovq   %r10, %xmm7        # 0.125

.macro SWEEP S, D
        leaq    (\S,%r9), %r12
        leaq    (\D,%r9), %r13
        movq    %rsi, %r10
        subq    $2, %r10
1:
        leaq    8(%r12,%r8), %r14
        leaq    8(%r13,%r8), %r15
        movq    %rsi, %r11
        subq    $2, %r11
2:
        movq    %rsi, %rbx
        subq    $2, %rbx
3:
        vmovsd  (%r14), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm2      # 2c
        # i axis
        vmovsd  (%r14,%r9), %xmm3
        vaddsd  (%r14,%rbp), %xmm3, %xmm3
        vsubsd  %xmm2, %xmm3, %xmm3
        vmulsd  %xmm7, %xmm3, %xmm3
        # j axis
        vmovsd  (%r14,%r8), %xmm4
        vaddsd  (%r14,%rax), %xmm4, %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4
        vmulsd  %xmm7, %xmm4, %xmm4
        # k axis
        vmovsd  8(%r14), %xmm5
        vaddsd  -8(%r14), %xmm5, %xmm5
        vsubsd  %xmm2, %xmm5, %xmm5
        vmulsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm5, %xmm3, %xmm3
        vaddsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r15)
        addq    $8, %r14
        addq    $8, %r15
        decq    %rbx
        jnz     3b
        addq    $16, %r14
        addq    $16, %r15
        decq    %r11
        jnz     2b
        addq    %r9, %r12
        addq    %r9, %r13
        decq    %r10
        jnz     1b
.endm

10:
        SWEEP   %rdx, %rcx
        SWEEP   %rcx, %rdx
        decq    %rdi
        jnz     10b

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size heat3d, .-heat3d
        .section .note.GNU-stack,"",@progbits
