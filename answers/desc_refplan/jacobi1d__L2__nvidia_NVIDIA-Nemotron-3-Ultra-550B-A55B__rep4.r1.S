.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    shl     $1, %rdi                /* rdi = 2 * tsteps (half-step count) */

    mov     %rsi, %r9               /* r9 = n */
    dec     %r9                     /* r9 = n - 1 (scalar loop limit) */

    mov     %rsi, %r8               /* r8 = n */
    sub     $2, %r8                 /* r8 = n - 2 */
    and     $-4, %r8                /* r8 = (n - 2) & -4 */
    add     $1, %r8                 /* r8 = 1 + ((n - 2) & -4) (vector loop limit) */

    vbroadcastsd .LC0(%rip), %ymm2  /* ymm2 = 3.0 in all four lanes */

.L_half_step:
    mov     $1, %rax                /* i = 1 */

.L_vec_loop:
    cmp     %r8, %rax
    jge     .L_scalar_loop

    vmovupd -8(%rdx,%rax,8), %ymm0  /* load src[i-1 .. i+2] */
    vmovupd (%rdx,%rax,8), %ymm1    /* load src[i   .. i+3] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1   /* load src[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0     /* divide by 3.0 */
    vmovupd %ymm0, (%rcx,%rax,8)    /* store dst[i .. i+3] */

    add     $4, %rax
    jmp     .L_vec_loop

.L_scalar_loop:
    cmp     %r9, %rax
    jge     .L_half_step_done

    vmovsd  -8(%rdx,%rax,8), %xmm0  /* load src[i-1] */
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0  /* + src[i] */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0 /* + src[i+1] */
    vdivsd  .LC0(%rip), %xmm0, %xmm0     /* / 3.0 */
    vmovsd  %xmm0, (%rcx,%rax,8)         /* store dst[i] */

    inc     %rax
    jmp     .L_scalar_loop

.L_half_step_done:
    xchg    %rdx, %rcx              /* swap source and destination pointers */
    dec     %rdi
    jnz     .L_half_step

    vzeroupper
    ret

.Lend_jacobi1d:
.size jacobi1d, .Lend_jacobi1d - jacobi1d

.section .rodata
.align 8
.LC0:
    .quad 0x4008000000000000        /* 3.0 as double */

