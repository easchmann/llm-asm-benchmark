/* jacobi2d: 2-D Jacobi stencil, x86-64, System V ABI, AT&T syntax
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each time step performs two passes (A -> B, then B -> A).  We run a
 * loop of 2*tsteps passes over alternating source/destination arrays.
 * Only interior points (1 <= i,j <= n-2) are written.  The inner loop
 * over columns is vectorized with AVX (4 doubles/ymm) plus a scalar tail.
 */
    .text
    .p2align 4
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    leaq    (%rdi,%rdi), %r10       /* pass counter = 2*tsteps */
    movq    %rdx, %r8               /* src = A */
    movq    %rcx, %r9               /* dst = B */
    leaq    (,%rsi,8), %rax         /* row size in bytes = 8*n */
    vbroadcastsd .LC0(%rip), %ymm5  /* 0.2 in all four lanes */

.Lpass_loop:
    leaq    (%r8,%rax), %r11        /* mid  = src + rowbytes (row i = 1) */
    leaq    (%r9,%rax), %rdi        /* dstrow = dst + rowbytes */
    leaq    -2(%rsi), %rcx          /* interior row count = n-2 */

.Lrow_loop:
    movq    %r11, %r12
    subq    %rax, %r12              /* up   = mid - rowbytes (row i-1) */
    leaq    (%r11,%rax), %r13       /* down = mid + rowbytes (row i+1) */

    leaq    -2(%rsi), %rdx          /* m = n-2 interior columns */
    movq    %rdx, %r14
    andq    $-4, %r14               /* column count handled by vectors */

    movl    $1, %ebx                /* j = 1 */
    testq   %r14, %r14
    jz      .Ltail

    .p2align 4
.Lvec_loop:                         /* 4 columns per iteration */
    vmovupd (%r11,%rbx,8), %ymm0    /* center */
    vaddpd  -8(%r11,%rbx,8), %ymm0, %ymm0   /* + left  */
    vaddpd  8(%r11,%rbx,8), %ymm0, %ymm0    /* + right */
    vaddpd  (%r12,%rbx,8), %ymm0, %ymm0     /* + up    */
    vaddpd  (%r13,%rbx,8), %ymm0, %ymm0     /* + down  */
    vmulpd  %ymm5, %ymm0, %ymm0             /* * 0.2   */
    vmovupd %ymm0, (%rdi,%rbx,8)
    addq    $4, %rbx
    cmpq    %r14, %rbx
    jle     .Lvec_loop

.Ltail:
    cmpq    %rdx, %rbx              /* any remaining columns j <= n-2? */
    jg      .Lrow_done

.Lscalar_loop:                      /* one column per iteration */
    vmovsd  (%r11,%rbx,8), %xmm0
    vaddsd  -8(%r11,%rbx,8), %xmm0, %xmm0
    vaddsd  8(%r11,%rbx,8), %xmm0, %xmm0
    vaddsd  (%r12,%rbx,8), %xmm0, %xmm0
    vaddsd  (%r13,%rbx,8), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rbx,8)
    incq    %rbx
    cmpq    %rdx, %rbx
    jle     .Lscalar_loop

.Lrow_done:
    addq    %rax, %r11              /* next row */
    addq    %rax, %rdi
    decq    %rcx
    jnz     .Lrow_loop

    xchgq   %r8, %r9                /* swap source/destination */
    decq    %r10
    jnz     .Lpass_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
