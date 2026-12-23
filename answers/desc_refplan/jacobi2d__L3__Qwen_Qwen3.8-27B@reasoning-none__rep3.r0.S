/*
 * jacobi2d - 2D Jacobi iteration
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V ABI:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 32
.Ltwo_tenths:
    .double 0.2
    .section .text

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */

    /* rdi = 2 * tsteps (number of half-steps) */
    leaq    (%rdi,%rdi), %rdi

    /* r15 = 8 * n (row stride in bytes) */
    leaq    (%rsi,%rsi,7), %r15

    /* Broadcast 0.2 into ymm0 */
    vmovsd  .Ltwo_tenths(%rip), %xmm0
    vmovddup %xmm0, %ymm0
    vmovddup %xmm0, %xmm0

.Lhalfstep_loop:
    /*
     * Source = rdx, Destination = rcx
     * Initialize row pointers for i=1:
     *   rbx = src row 0
     *   r12 = src row 1
     *   r13 = src row 2
     *   r14 = dst row 1
     */
    movq    %rdx, %rbx
    leaq    (%rdx,%r15), %r12
    leaq    (%rdx,%r15,2), %r13
    leaq    (%rcx,%r15), %r14

    /* Number of interior rows = n - 2 */
    leaq    -2(%rsi), %r11
    testq   %r11, %r11
    jle     .Lhalfstep_done

.Lrow_loop:
    /*
     * Interior columns: 1 to n-2, count = n-2
     * Vector part: 4 columns at a time starting from col 1.
     * Number of vector iterations = (n-2) / 4
     */
    leaq    -2(%rsi), %r10
    movq    %r10, %rax
    shrq    $2, %rax

    movq    $8, %r8               /* byte offset for col 1 */

    testq   %rax, %rax
    jle     .Lscalar_start

.Lvec_loop:
    vmovupd (%rbx,%r8), %ymm1     /* up */
    vmovupd (%r12,%r8), %ymm2     /* centre */
    vmovupd -8(%r12,%r8), %ymm3   /* left */
    vmovupd 8(%r12,%r8), %ymm4    /* right */
    vmovupd (%r13,%r8), %ymm5     /* down */

    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm2, %ymm2

    vmulpd  %ymm0, %ymm2, %ymm2

    vmovupd %ymm2, (%r14,%r8)

    addq    $32, %r8
    decq    %rax
    jne     .Lvec_loop

.Lscalar_start:
    /* End byte offset for last interior col (n-2) is 8*(n-2).
     * We process while r8 < 8*(n-1). */
    leaq    -1(%rsi), %r9
    salq    $3, %r9               /* r9 = 8*(n-1) */

.Lscalar_loop:
    cmpl    %r9, %r8
    jge     .Lrow_done

    movsd   (%r12,%r8), %xmm2
    addsd   -8(%r12,%r8), %xmm2
    addsd   8(%r12,%r8), %xmm2
    addsd   (%rbx,%r8), %xmm2
    addsd   (%r13,%r8), %xmm2
    mulpd   %xmm0, %xmm2, %xmm2
    movsd   %xmm2, (%r14,%r8)

    addq    $8, %r8
    jmp     .Lscalar_loop

.Lrow_done:
    addq    %r15, %rbx
    addq    %r15, %r12
    addq    %r15, %r13
    addq    %r15, %r14

    decq    %r11
    jne     .Lrow_loop

.Lhalfstep_done:
    xchgq   %rdx, %rcx

    decq    %rdi
    jne     .Lhalfstep_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
