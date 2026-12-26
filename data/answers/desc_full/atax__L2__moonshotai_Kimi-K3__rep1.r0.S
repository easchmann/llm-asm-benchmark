    .text
    .p2align 4
    .globl atax
    .type atax, @function
atax:
    pushq %rbx

    movq %rdi, %r10         /* r10 = m */
    movq %rsi, %r11         /* r11 = n */
    movq %rdx, %rdi         /* rdi = current row of A */

    movq %r11, %rbx
    andq $-8, %rbx          /* largest multiple of 8 <= n */
    movq %r11, %rdx
    andq $-4, %rdx          /* largest multiple of 4 <= n */

    /* Zero y. */
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %esi, %esi

.Lzero_y_8:
    cmpq %rbx, %rsi
    jge .Lzero_y_4
    vmovupd %ymm0, (%r8,%rsi,8)
    vmovupd %ymm0, 32(%r8,%rsi,8)
    addq $8, %rsi
    jmp .Lzero_y_8

.Lzero_y_4:
    cmpq %rdx, %rsi
    jge .Lzero_y_scalar
    vmovupd %ymm0, (%r8,%rsi,8)
    addq $4, %rsi

.Lzero_y_scalar:
    cmpq %r11, %rsi
    jge .Lrows_start
    vmovsd %xmm0, (%r8,%rsi,8)
    incq %rsi
    jmp .Lzero_y_scalar

.Lrows_start:
    xorl %eax, %eax         /* i = 0 */

.Lrow_loop:
    cmpq %r10, %rax
    jge .Lfinish

    /*
     * tmp[i] = dot(A[i, 0:n], x[0:n]).
     * Two accumulators are used for the 8-wide main loop.
     */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    xorl %esi, %esi         /* j = 0 */

.Ldot_8:
    cmpq %rbx, %rsi
    jge .Ldot_4

    vmovupd (%rdi,%rsi,8), %ymm2
    vmulpd (%rcx,%rsi,8), %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    vmovupd 32(%rdi,%rsi,8), %ymm3
    vmulpd 32(%rcx,%rsi,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    addq $8, %rsi
    jmp .Ldot_8

.Ldot_4:
    cmpq %rdx, %rsi
    jge .Ldot_reduce

    vmovupd (%rdi,%rsi,8), %ymm2
    vmulpd (%rcx,%rsi,8), %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $4, %rsi

.Ldot_reduce:
    vaddpd %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.Ldot_scalar:
    cmpq %r11, %rsi
    jge .Ldot_done

    vmovsd (%rdi,%rsi,8), %xmm1
    vmulsd (%rcx,%rsi,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rsi
    jmp .Ldot_scalar

.Ldot_done:
    vmovsd %xmm0, (%r9,%rax,8)

    /* y += tmp[i] * A[i, 0:n]. */
    vbroadcastsd (%r9,%rax,8), %ymm1
    xorl %esi, %esi         /* j = 0 */

.Lupdate_8:
    cmpq %rbx, %rsi
    jge .Lupdate_4

    vmovupd (%rdi,%rsi,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%r8,%rsi,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rsi,8)

    vmovupd 32(%rdi,%rsi,8), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd 32(%r8,%rsi,8), %ymm3, %ymm3
    vmovupd %ymm3, 32(%r8,%rsi,8)

    addq $8, %rsi
    jmp .Lupdate_8

.Lupdate_4:
    cmpq %rdx, %rsi
    jge .Lupdate_scalar

    vmovupd (%rdi,%rsi,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%r8,%rsi,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rsi,8)

    addq $4, %rsi

.Lupdate_scalar:
    cmpq %r11, %rsi
    jge .Lnext_row

    vmovsd (%rdi,%rsi,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%r8,%rsi,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r8,%rsi,8)

    incq %rsi
    jmp .Lupdate_scalar

.Lnext_row:
    leaq (%rdi,%r11,8), %rdi   /* Advance to the next row of A. */
    incq %rax
    jmp .Lrow_loop

.Lfinish:
    popq %rbx
    vzeroupper
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
