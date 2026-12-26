    .text
    .globl jacobi2d
    .type  jacobi2d, @function

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13

    add     %rdi, %rdi                      /* 2 * tsteps half-steps        */
    lea     -1(%rsi), %r13                  /* n - 1                        */
    vbroadcastsd .Ltwo_tenths(%rip), %ymm15

.Lhalf:
    lea     (%rdx,%rsi,8), %r10             /* source row   i   (i = 1)     */
    mov     %rdx, %rbx                      /* source row   i-1             */
    lea     (%r10,%rsi,8), %r12             /* source row   i+1             */
    lea     (%rcx,%rsi,8), %r11             /* destination row i            */
    mov     $1, %r8                         /* row index i                  */
    lea     -2(%rsi), %rax                  /* n - 2                        */
    and     $-4, %rax
    add     $1, %rax                        /* 1 + ((n-2) & -4)             */

.Lrow:
    mov     $1, %r9                         /* column index j               */
    cmp     %rax, %r9
    jae     .Lscal
.Lvec:
    vmovupd (%r10,%r9,8), %ymm0             /* A[i][j]                      */
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0    /* + A[i][j-1]                  */
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0     /* + A[i][j+1]                  */
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0      /* + A[i+1][j]                  */
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0      /* + A[i-1][j]                  */
    vmulpd  %ymm15, %ymm0, %ymm0            /* * 0.2                        */
    vmovupd %ymm0, (%r11,%r9,8)
    add     $4, %r9
    cmp     %rax, %r9
    jb      .Lvec
.Lscal:
    cmp     %r13, %r9                       /* j < n - 1 ?                  */
    jae     .Lrowend
.Lscloop:
    vmovsd  (%r10,%r9,8), %xmm0             /* A[i][j]                      */
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0    /* + A[i][j-1]                  */
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0     /* + A[i][j+1]                  */
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0      /* + A[i+1][j]                  */
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0      /* + A[i-1][j]                  */
    vmulsd  %xmm15, %xmm0, %xmm0            /* * 0.2                        */
    vmovsd  %xmm0, (%r11,%r9,8)
    add     $1, %r9
    cmp     %r13, %r9
    jb      .Lscloop
.Lrowend:
    lea     (%rbx,%rsi,8), %rbx             /* advance row i-1              */
    lea     (%r10,%rsi,8), %r10             /* advance row i                */
    lea     (%r12,%rsi,8), %r12             /* advance row i+1              */
    lea     (%r11,%rsi,8), %r11             /* advance destination row      */
    add     $1, %r8
    cmp     %r13, %r8                       /* i < n - 1 ?                  */
    jb      .Lrow

    /* swap source and destination for the next half-step */
    mov     %rdx, %rax
    mov     %rcx, %rdx
    mov     %rax, %rcx
    sub     $1, %rdi
    jnz     .Lhalf

    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret

    .section .rodata
    .align 8
.Ltwo_tenths:
    .double 0.2
