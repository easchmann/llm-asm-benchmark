/*
 * jacobi2d - 2D Jacobi relaxation
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V calling convention:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

    .text
    .globl jacobi2d
    .type   jacobi2d, @function

jacobi2d:
    push    %rbx
    push    %r12
    push    %r10
    push    %r11
    push    %r12

    /* rdi = 2 * tsteps (number of half-steps) */
    shl     $1, %rdi

    /* Pre-broadcast 0.2 into ymm15 */
    vmovsd  .L02(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

.Lhalf_step:
    /*
     * rdx = src base, rcx = dst base, rsi = n
     * Row stride = 8 * n
     */
    lea     (%rsi,%rsi), %rax      /* 2n */
    lea     (%rax,%rax), %rax      /* 4n */
    lea     (%rax,%rax), %rax      /* 8n */

    lea     (%rdx,%rax), %r10      /* src row 1 */
    lea     (%rcx,%rax), %r11      /* dst row 1 */
    mov     %rdx, %rbx             /* src row 0 */
    lea     (%rdx,%rax,2), %r12    /* src row 2 */

    mov     $1, %r8               /* i = 1 */

.Lrow_loop:
    /*
     * Vector part: process 4 doubles at a time starting at j=1
     * We need at least 4 elements from j=1 to j+3, all interior (j+3 <= n-2)
     * So j+3 <= n-2 => j <= n-5
     * j starts at 1, increments by 4
     *
     * Scalar part: remaining elements
     */
    lea     -5(%rsi), %rax        /* n - 5: max j for vector */
    mov     $1, %r9               /* j = 1 */

    cmp     %r9, %rax
    jl      .Lscalar_start        /* if 1 > n-5, skip vector part */

.Lvec:
    /* Check if we can process a vector group starting at r9 */
    cmp     %r9, %rax
    jg      .Lscalar_start

    mov     %r9, %rax
    shl     $3, %rax              /* 8 * j */

    vmovupd (%r10,%rax), %ymm0    /* centre: (i, j) to (i, j+3) */
    vmovupd -8(%r10,%rax), %ymm1  /* left:   (i, j-1) to (i, j+2) */
    vmovupd 8(%r10,%rax), %ymm2   /* right:  (i, j+1) to (i, j+4) */

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd (%rbx,%rax), %ymm1    /* up:   (i-1, j) to (i-1, j+3) */
    vmovupd (%r12,%rax), %ymm2    /* down: (i+1, j) to (i+1, j+3) */

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax)

    add     $4, %r9
    cmp     %r9, %rax
    jle     .Lvec

.Lscalar_start:
.Lscalar:
    lea     -1(%rsi), %rax
    cmp     %rax, %r9
    jge     .Lrow_done

    mov     %r9, %rax
    shl     $3, %rax              /* 8 * j */

    movsd   (%r10,%rax), %xmm0
    movsd   -8(%r10,%rax), %xmm1
    movsd   8(%r10,%rax), %xmm2

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0

    movsd   (%rbx,%rax), %xmm1
    movsd   (%r12,%rax), %xmm2

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0

    mulsd   .L02(%rip), %xmm0
    movsd   %xmm0, (%r11,%rax)

    add     $1, %r9
    jmp     .Lscalar

.Lrow_done:
    /* Advance row pointers by 8*n */
    lea     (%rsi,%rsi), %rax
    lea     (%rax,%rax), %rax
    lea     (%rax,%rax), %rax

    add     %rax, %rbx
    add     %rax, %r10
    add     %rax, %r12
    add     %rax, %r11

    add     $1, %r8

    lea     -1(%rsi), %rax
    cmp     %rax, %r8
    jl      .Lrow_loop

    /* Swap source and destination */
    xchg    %rdx, %rcx

    dec     %rdi
    jne     .Lhalf_step

    vzeroupper
    pop     %r12
    pop     %r11
    pop     %r10
    pop     %rbx
    pop     %r12
    ret

    .section .rodata
    .align 8
.L02:
    .double 0.2

    .section .text
    .size jacobi2d, . - jacobi2d
