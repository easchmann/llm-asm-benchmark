        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12

        vbroadcastsd %xmm0, %ymm0           /* ymm0 = alpha in all 4 lanes (xmm0 keeps alpha) */

        movq    %rsi, %r12
        andq    $-4, %r12                   /* r12 = n & -4 */

        xorl    %r9d, %r9d                  /* i = 0 */
        movq    %rcx, %r8                   /* r8 = &B[i][0] */

.Li_loop:
        cmpq    %rdi, %r9                   /* i < m ? */
        jge     .Ldone

        leaq    1(%r9), %r11                /* k = i+1 */
        cmpq    %rdi, %r11                  /* k < m ? */
        jge     .Lscale

        /* rax = &A[k][i] = A + 8*(k*m + i) */
        movq    %r11, %rax
        imulq   %rdi, %rax                  /* k*m */
        leaq    (%rax,%r9), %rax            /* k*m + i */
        leaq    (%rdx,%rax,8), %rax
        /* r10 = &B[k][0] = B + 8*(k*n) */
        movq    %r11, %r10
        imulq   %rsi, %r10                  /* k*n */
        leaq    (%rcx,%r10,8), %r10

.Lk_loop:
        vbroadcastsd (%rax), %ymm2          /* ymm2 = A[k][i] broadcast */

        xorl    %ebx, %ebx                  /* j = 0 */
        cmpq    %r12, %rbx
        jge     .Lk_scalar

.Lk_vec:                                    /* B[i][j] += A[k][i] * B[k][j] */
        vmovupd (%r8,%rbx,8), %ymm3
        vmovupd (%r10,%rbx,8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jl      .Lk_vec

.Lk_scalar:                                 /* tail j = (n&-4) .. n-1 */
        cmpq    %rsi, %rbx
        jge     .Lk_next
.Lk_sloop:
        vmovsd  (%r8,%rbx,8), %xmm3
        vmovsd  (%r10,%rbx,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4         /* xmm2 low lane = A[k][i] */
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        addq    $1, %rbx
        cmpq    %rsi, %rbx
        jl      .Lk_sloop

.Lk_next:                                   /* next k: pointers advance by 8*m and 8*n */
        leaq    (%rax,%rdi,8), %rax
        leaq    (%r10,%rsi,8), %r10
        addq    $1, %r11
        cmpq    %rdi, %r11
        jl      .Lk_loop

.Lscale:                                    /* B[i][*] *= alpha */
        xorl    %ebx, %ebx
        cmpq    %r12, %rbx
        jge     .Lscale_scalar

.Lscale_vec:
        vmovupd (%r8,%rbx,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jl      .Lscale_vec

.Lscale_scalar:
        cmpq    %rsi, %rbx
        jge     .Lnext_i
.Lscale_sloop:
        vmovsd  (%r8,%rbx,8), %xmm3         /* xmm0 low lane = alpha */
        vmulsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        addq    $1, %rbx
        cmpq    %rsi, %rbx
        jl      .Lscale_sloop

.Lnext_i:
        leaq    (%r8,%rsi,8), %r8           /* r8 = &B[i+1][0] */
        addq    $1, %r9
        jmp     .Li_loop

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
