.text
.globl syrk
.type syrk, @function

syrk:
    pushq   %rbx

    /* rbx = m rounded down to a multiple of four. */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* r9 = current C row, r8 = row i of A, rdx = i. */
    movq    %rdx, %r9
    movq    %rcx, %r8
    xorl    %edx, %edx

.Lrow_loop:
    /* For every row, j starts at zero and A row j starts at A. */
    movq    %rcx, %r10
    xorl    %r11d, %r11d

.Lcolumn_loop:
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax

.Ldot_vector:
    cmpq    %rbx, %rax
    jae     .Ldot_reduce

    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Ldot_vector

.Ldot_reduce:
    /* Reduce the four vector lanes to the low scalar of xmm2. */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.Ldot_tail:
    cmpq    %rsi, %rax
    jge     .Lupdate_C

    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Ldot_tail

.Lupdate_C:
    /* C[i][j] = beta * C[i][j] + alpha * dot. */
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  (%r9,%r11,8), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)

    /* Advance to row j+1 of A and continue while j <= i. */
    incq    %r11
    leaq    (,%rsi,8), %rax
    addq    %rax, %r10
    cmpq    %rdx, %r11
    jle     .Lcolumn_loop

    /* Advance both current matrix rows and increment i. */
    leaq    (,%rdi,8), %rax
    addq    %rax, %r9
    leaq    (,%rsi,8), %rax
    addq    %rax, %r8
    incq    %rdx
    cmpq    %rdi, %rdx
    jl      .Lrow_loop

    popq    %rbx
    vzeroupper
    ret

.size syrk, .-syrk
.section .note.GNU-stack,"",@progbits
