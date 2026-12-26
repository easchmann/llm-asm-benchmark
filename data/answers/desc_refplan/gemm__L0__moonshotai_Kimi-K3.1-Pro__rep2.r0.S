.text
.globl gemm
.type gemm, @function

gemm:
    pushq   %rbx

    /* rbx = number of columns handled by the four-wide vector loops. */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* Keep beta broadcast in ymm5; xmm0 and xmm1 retain alpha and beta. */
    vbroadcastsd %xmm1, %ymm5

.Lrow_loop:
    xorl    %eax, %eax                  /* j = 0 */

.Lscale_vector_loop:
    cmpq    %rbx, %rax
    jge     .Lscale_scalar_loop

    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lscale_vector_loop

.Lscale_scalar_loop:
    cmpq    %rsi, %rax
    jge     .Lscale_finished

    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lscale_scalar_loop

.Lscale_finished:
    xorl    %r11d, %r11d                /* k = 0 */
    movq    %r9, %r10                   /* Restart at B[0][0] for this row. */

.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lrow_finished

    /* s = alpha * A[i][k], broadcast to all four vector lanes. */
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax                  /* j = 0 */

.Lproduct_vector_loop:
    cmpq    %rbx, %rax
    jge     .Lproduct_scalar_loop

    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lproduct_vector_loop

.Lproduct_scalar_loop:
    cmpq    %rsi, %rax
    jge     .Lk_finished

    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rcx,%rax,8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lproduct_scalar_loop

.Lk_finished:
    leaq    (%r10,%rsi,8), %r10         /* Advance to the next row of B. */
    incq    %r11
    jmp     .Lk_loop

.Lrow_finished:
    leaq    (%rcx,%rsi,8), %rcx         /* Next row of C. */
    leaq    (%r8,%rdx,8), %r8           /* Next row of A. */
    decq    %rdi
    jnz     .Lrow_loop

    popq    %rbx
    vzeroupper
    ret

.size gemm, .-gemm
.section .note.GNU-stack,"",@progbits
