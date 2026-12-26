        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Save the arguments and initialize stable row/stride state. */
        movq    %rdi, %r12              /* n */
        movq    %rsi, %r13              /* m */
        movq    %rdx, %r14              /* current C row */
        movq    %rcx, %r15              /* original A base */
        movq    %rcx, %r11              /* current A row i */

        leaq    0(,%rdi,8), %r8         /* C row stride: 8*n */
        leaq    0(,%rsi,8), %r9         /* A row stride: 8*m */
        movq    %r9, %r10
        shlq    $2, %r10                /* four A rows: 32*m */

        vbroadcastsd %xmm1, %ymm2       /* four copies of beta */

        /* Construct gather offsets [0, 8*m, 16*m, 24*m]. */
        vpxor   %xmm8, %xmm8, %xmm8
        vpinsrq $1, %r9, %xmm8, %xmm8
        leaq    (%r9,%r9), %rax
        vmovq   %rax, %xmm9
        leaq    (%r9,%r9,2), %rax
        vpinsrq $1, %rax, %xmm9, %xmm9
        vinserti128 $1, %xmm9, %ymm8, %ymm8

        xorl    %ebx, %ebx              /* i = 0 */

.Lrow_loop:
        leaq    1(%rbx), %rbp           /* L = i + 1 */
        movq    %rbp, %rsi
        andq    $-4, %rsi               /* V = L rounded down to a multiple of 4 */

        /* Scale C[i*n+j] by beta for 0 <= j <= i. */
        movq    %r14, %rdx
        xorl    %eax, %eax              /* j = 0 */

.Lscale_vector_test:
        cmpq    %rsi, %rax
        jae     .Lscale_tail_test

        vmovupd (%rdx), %ymm6
        vmulpd  %ymm2, %ymm6, %ymm6
        vmovupd %ymm6, (%rdx)

        addq    $32, %rdx
        addq    $4, %rax
        jmp     .Lscale_vector_test

.Lscale_tail_test:
        cmpq    %rbp, %rax
        jae     .Lscale_done

        vmovsd  (%rdx), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vmovsd  %xmm6, (%rdx)

        addq    $8, %rdx
        incq    %rax
        jmp     .Lscale_tail_test

.Lscale_done:
        xorl    %edi, %edi              /* k = 0 */

.Lk_test:
        cmpq    %r13, %rdi
        jae     .Lrow_done

        /* t = alpha * A[i*m+k]. */
        vmovsd  (%r11,%rdi,8), %xmm3
        vmulsd  %xmm3, %xmm0, %xmm3
        vbroadcastsd %xmm3, %ymm4

        xorl    %eax, %eax              /* j = 0 */
        movq    %r14, %rdx              /* C[i*n] */
        leaq    (%r15,%rdi,8), %rcx     /* &A[0*m+k] */

.Lupdate_vector_test:
        cmpq    %rsi, %rax
        jae     .Lupdate_tail_test

        /* Gather A[(j+r)*m+k], r = 0,1,2,3. */
        vpcmpeqd %ymm7, %ymm7, %ymm7
        vgatherqpd %ymm7, (%rcx,%ymm8,1), %ymm5

        vmovupd (%rdx), %ymm6
        vmulpd  %ymm5, %ymm4, %ymm5     /* t * gathered A values */
        vaddpd  %ymm5, %ymm6, %ymm6
        vmovupd %ymm6, (%rdx)

        addq    $32, %rdx
        addq    %r10, %rcx
        addq    $4, %rax
        jmp     .Lupdate_vector_test

.Lupdate_tail_test:
        cmpq    %rbp, %rax
        jae     .Lk_done

        vmovsd  (%rcx), %xmm5
        vmulsd  %xmm5, %xmm3, %xmm5
        vmovsd  (%rdx), %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, (%rdx)

        addq    $8, %rdx
        addq    %r9, %rcx
        incq    %rax
        jmp     .Lupdate_tail_test

.Lk_done:
        incq    %rdi
        jmp     .Lk_test

.Lrow_done:
        incq    %rbx
        addq    %r8, %r14
        addq    %r9, %r11
        cmpq    %r12, %rbx
        jb      .Lrow_loop

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
