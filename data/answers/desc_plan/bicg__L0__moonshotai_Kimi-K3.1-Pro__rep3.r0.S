    .text
    .globl bicg
    .type bicg, @function
bicg:
    /* Load the seventh argument before adjusting the stack pointer. */
    movq    8(%rsp), %r10           /* r */

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              /* m */
    movq    %rsi, %rbp              /* n */
    movq    %rdx, %r12              /* current A row */
    movq    %rcx, %r13              /* s */
    movq    %r8,  %r14              /* q */
    movq    %r9,  %r15              /* p */

    movq    %rbx, %r11
    andq    $-4, %r11               /* m4 = m & ~3 */

    /* Initialize s[0..m-1] to zero. */
    xorl    %esi, %esi              /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0

.Linit_s_vector:
    cmpq    %r11, %rsi
    jge     .Linit_s_scalar
    vmovupd %ymm0, (%r13,%rsi,8)
    addq    $4, %rsi
    jmp     .Linit_s_vector

.Linit_s_scalar:
    xorl    %eax, %eax
.Linit_s_scalar_loop:
    cmpq    %rbx, %rsi
    jge     .Linit_done
    movq    %rax, (%r13,%rsi,8)
    incq    %rsi
    jmp     .Linit_s_scalar_loop

.Linit_done:
    xorl    %edi, %edi              /* i = 0 */

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0      /* vector accumulator for q[i] */
    vbroadcastsd (%r10,%rdi,8), %ymm3

    movq    %r12, %rdx              /* current A element */
    movq    %r13, %rcx              /* current s element */
    movq    %r15, %r9               /* current p element */
    xorl    %esi, %esi              /* j = 0 */

.Linner_vector:
    cmpq    %r11, %rsi
    jge     .Lreduce_q

    vmovupd (%rdx), %ymm1           /* four A values */
    vmovupd (%r9), %ymm2            /* four p values */
    vmovupd (%rcx), %ymm4           /* four current s values */

    vmulpd  %ymm3, %ymm1, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx)

    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $32, %rdx
    addq    $32, %rcx
    addq    $32, %r9
    addq    $4, %rsi
    jmp     .Linner_vector

.Lreduce_q:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

.Linner_scalar:
    cmpq    %rbx, %rsi
    jge     .Lrow_done

    vmovsd  (%rdx), %xmm1           /* A[i*m+j] */
    vmovsd  (%r9), %xmm2            /* p[j] */
    vmovsd  (%rcx), %xmm4           /* s[j] */

    vmulsd  %xmm3, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx)

    vmulsd  %xmm2, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    $8, %rdx
    addq    $8, %rcx
    addq    $8, %r9
    incq    %rsi
    jmp     .Linner_scalar

.Lrow_done:
    vmovsd  %xmm0, (%r14,%rdi,8)    /* q[i] */
    movq    %rdx, %r12              /* advance to the next A row */
    incq    %rdi
    cmpq    %rbp, %rdi
    jl      .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
