    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          /* rows remaining = m */
    movq    %r9,  %r14          /* current tmp element */
    movq    %rdx, %r13          /* current A row */
    movq    %rsi, %r12
    salq    $3, %r12            /* row size in bytes = 8*n */

    movq    %rsi, %rdi
    andq    $-4, %rdi           /* nvec = n & ~3 */

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Linit_y_vector:
    cmpq    %rdi, %rax
    jge     .Linit_y_scalar
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Linit_y_vector

.Linit_y_scalar:
    cmpq    %rsi, %rax
    jge     .Lrow_loop
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Linit_y_scalar

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0  /* packed dot-product accumulator */
    xorl    %eax, %eax

.Ldot_vector:
    cmpq    %rdi, %rax
    jge     .Ldot_reduce
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Ldot_vector

.Ldot_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar:
    cmpq    %rsi, %rax
    jge     .Ldot_done
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ldot_scalar

.Ldot_done:
    vmovsd  %xmm0, (%r14)        /* tmp[i] */
    vbroadcastsd (%r14), %ymm3

    xorl    %eax, %eax

.Lupdate_y_vector:
    cmpq    %rdi, %rax
    jge     .Lupdate_y_scalar
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%r8,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lupdate_y_vector

.Lupdate_y_scalar:
    cmpq    %rsi, %rax
    jge     .Lrow_done
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lupdate_y_scalar

.Lrow_done:
    addq    %r12, %r13
    addq    $8, %r14
    decq    %r15
    jnz     .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
