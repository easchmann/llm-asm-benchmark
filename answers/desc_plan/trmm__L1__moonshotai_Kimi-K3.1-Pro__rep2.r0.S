    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save the incoming arguments before repurposing their registers. */
    movq    %rdi, %r12              /* r12 = m */
    movq    %rsi, %r13              /* r13 = n */
    movq    %rdx, %r14              /* r14 = A */
    movq    %rcx, %r15              /* r15 = current B row */

    leaq    (, %rdi, 8), %rdi        /* rdi = 8*m, A row stride */
    leaq    (, %rsi, 8), %rsi        /* rsi = 8*n, B row stride */

    movq    %r13, %rcx
    andq    $-4, %rcx                /* rcx = n rounded down to multiple of 4 */

    vbroadcastsd %xmm0, %ymm1        /* ymm1 = four copies of alpha */
    xorl    %ebx, %ebx               /* rbx = i = 0 */

.Lrow_test:
    cmpq    %r12, %rbx
    jae     .Ldone

    /* Terms in this row: m-i-1.  Compute &A[i+1][i] if any exist. */
    movq    %r12, %r10
    subq    %rbx, %r10
    decq    %r10
    jz      .Lcolumns_begin

    leaq    1(%rbx), %rax
    imulq   %r12, %rax               /* (i+1)*m */
    addq    %rbx, %rax               /* (i+1)*m+i */
    leaq    (%r14, %rax, 8), %rbp

.Lcolumns_begin:
    xorl    %edx, %edx               /* rdx = j = 0 */

.Lvector_test:
    cmpq    %rcx, %rdx
    jae     .Lscalar_test

    /* Process B[i][j..j+3]. */
    leaq    (%r15, %rdx, 8), %r11
    vmovupd (%r11), %ymm2

    movq    %r12, %r10
    subq    %rbx, %r10
    decq    %r10                     /* r10 = m-i-1 */
    testq   %r10, %r10
    jz      .Lvector_scale

    movq    %rbp, %r8                /* &A[i+1][i] */
    leaq    (%r11, %rsi), %r9        /* &B[i+1][j] */

.Lvector_k_loop:
    vbroadcastsd (%r8), %ymm3
    vmovupd (%r9), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    addq    %rdi, %r8                /* next A row, same column i */
    addq    %rsi, %r9                /* next B row, same columns */
    decq    %r10
    jnz     .Lvector_k_loop

.Lvector_scale:
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11)
    addq    $4, %rdx
    jmp     .Lvector_test

.Lscalar_test:
    cmpq    %r13, %rdx
    jae     .Lrow_finished

    /* Process B[i][j]. */
    leaq    (%r15, %rdx, 8), %r11
    vmovsd  (%r11), %xmm2

    movq    %r12, %r10
    subq    %rbx, %r10
    decq    %r10                     /* r10 = m-i-1 */
    testq   %r10, %r10
    jz      .Lscalar_scale

    movq    %rbp, %r8                /* &A[i+1][i] */
    leaq    (%r11, %rsi), %r9        /* &B[i+1][j] */

.Lscalar_k_loop:
    vmovsd  (%r8), %xmm3
    vmovsd  (%r9), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    addq    %rdi, %r8
    addq    %rsi, %r9
    decq    %r10
    jnz     .Lscalar_k_loop

.Lscalar_scale:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11)
    incq    %rdx
    jmp     .Lscalar_test

.Lrow_finished:
    incq    %rbx
    addq    %rsi, %r15               /* advance to B's next row */
    jmp     .Lrow_test

.Ldone:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
