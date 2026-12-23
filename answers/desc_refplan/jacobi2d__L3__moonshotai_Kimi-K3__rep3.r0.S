/* jacobi2d.S
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx.
 *
 * Each time step is done as two "half-steps": A -> B, then B -> A.
 * The loop runs 2*tsteps half-steps, swapping source and destination
 * each time, so both arrays end up holding the correct final values.
 * Only interior elements (1 <= i,j <= n-2) are ever stored; the borders
 * are untouched. All vector loads/stores are unaligned AVX (256-bit).
 *
 * Register use inside the kernel:
 *   %rdi  half-steps remaining, %rsi n, %rdx source, %rcx destination
 *   %rbx  source row i-1, %r10 source row i, %r12 source row i+1
 *   %r11  destination row i, %r8 row index i, %r9 column index j
 *   %rax  vector-part end / loop bound n-1
 *   %ymm15  0.2 broadcast, %ymm0/%xmm0 temporaries
 */
    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq %rbx
    pushq %r12

    addq  %rdi, %rdi                  /* 2*tsteps half-steps */
    vbroadcastsd .LC0(%rip), %ymm15   /* 0.2 in all four lanes */

.Lhalf:
    /* set up row pointers for i = 1 (stride = 8*n bytes) */
    movq  %rdx, %rbx                  /* source row i-1 = row 0 */
    leaq  (%rdx,%rsi,8), %r10         /* source row i   = row 1 */
    leaq  (%r10,%rsi,8), %r12         /* source row i+1 = row 2 */
    leaq  (%rcx,%rsi,8), %r11         /* destination row 1    */
    movl  $1, %r8d                    /* i = 1 */

.Lrow:
    /* end of vector part: rax = 1 + ((n-2) & -4) */
    leaq  -2(%rsi), %rax
    andq  $-4, %rax
    incq  %rax
    movl  $1, %r9d                    /* j = 1 */
    cmpq  %rax, %r9
    jge   .Lscalar_setup

    /* vector part: four interior points per iteration, j += 4.
       A vector load of 4 doubles starting at column j uses
       neighbours at columns j-1 and j+1; the last right-neighbour
       load ends at most at column n-1, so it stays inside the row. */
.Lvec:
    vmovupd (%r10,%r9,8), %ymm0           /* centre */
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0  /* + left  */
    vaddpd   8(%r10,%r9,8), %ymm0, %ymm0  /* + right */
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0    /* + up    */
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0    /* + down  */
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)
    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvec

.Lscalar_setup:
    leaq  -1(%rsi), %rax              /* bound n-1 (columns and rows) */
    cmpq  %rax, %r9
    jge   .Lnextrow

    /* scalar part: same summation order as the vector part */
.Lscalar:
    vmovsd (%r10,%r9,8), %xmm0            /* centre */
    vaddsd -8(%r10,%r9,8), %xmm0, %xmm0   /* + left  */
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0   /* + right */
    vaddsd (%rbx,%r9,8), %xmm0, %xmm0     /* + up    */
    vaddsd (%r12,%r9,8), %xmm0, %xmm0     /* + down  */
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%r9,8)
    incq   %r9
    cmpq   %rax, %r9
    jl     .Lscalar

.Lnextrow:
    /* advance all four row pointers by one row (8*n bytes) */
    leaq  (%rbx,%rsi,8), %rbx
    leaq  (%r10,%rsi,8), %r10
    leaq  (%r12,%rsi,8), %r12
    leaq  (%r11,%rsi,8), %r11
    incq  %r8
    cmpq  %rax, %r8                   /* while (i < n-1) */
    jl    .Lrow

    xchgq %rdx, %rcx                  /* swap source and destination */
    decq  %rdi
    jne   .Lhalf

    vzeroupper
    popq  %r12
    popq  %rbx
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
