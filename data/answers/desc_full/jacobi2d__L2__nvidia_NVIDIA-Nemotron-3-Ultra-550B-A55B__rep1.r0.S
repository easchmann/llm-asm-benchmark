/* Jacobi 2D stencil implementation using AVX2.
 * Computes tsteps steps of a 5-point Jacobi iteration on interior points.
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 */
.section .rodata
.align 32
factor:
    .double 0.2, 0.2, 0.2, 0.2

.section .text
/* Macro for one stencil pass: src -> dst */
.macro STENCIL_PASS src dst
    /* Initialize pointers for first interior row (i = 1) */
    leaq (\src, %r8), %r12          /* base_curr = src + row_stride */
    movq \src, %r13                 /* base_up   = src */
    leaq (\src, %r8, 2), %r14       /* base_down = src + 2*row_stride */
    leaq (\dst, %r8), %r15          /* base_dest = dst + row_stride */
    movq %r9, %r10                  /* row_counter = ncols */

.Lrow_loop_\@:
    /* Column loop */
    movq $1, %r11                   /* j = 1 */
    leaq -3(%r9), %rax              /* rax = limit_vec = ncols - 3 */
    cmpq %rax, %r11
    jg .Ltail_loop_\@

.Lvec_loop_\@:
    /* Vectorized computation for 4 columns */
    vmovupd -8(%r12, %r11, 8), %ymm0   /* left   */
    vmovupd (%r12, %r11, 8), %ymm1     /* center */
    vmovupd 8(%r12, %r11, 8), %ymm2    /* right  */
    vmovupd (%r13, %r11, 8), %ymm3     /* up     */
    vmovupd (%r14, %r11, 8), %ymm4     /* down   */

    vaddpd %ymm0, %ymm1, %ymm5
    vaddpd %ymm5, %ymm2, %ymm5
    vaddpd %ymm5, %ymm3, %ymm5
    vaddpd %ymm5, %ymm4, %ymm5
    vmulpd %ymm5, %ymm15, %ymm5        /* multiply by 0.2 */
    vmovupd %ymm5, (%r15, %r11, 8)     /* store */

    addq $4, %r11
    cmpq %rax, %r11
    jle .Lvec_loop_\@

.Ltail_loop_\@:
    /* Scalar tail for remaining 1-3 columns */
    cmpq %r9, %r11
    jg .Lrow_done_\@

.Lscalar_loop_\@:
    vmovsd -8(%r12, %r11, 8), %xmm0
    vmovsd (%r12, %r11, 8), %xmm1
    vmovsd 8(%r12, %r11, 8), %xmm2
    vmovsd (%r13, %r11, 8), %xmm3
    vmovsd (%r14, %r11, 8), %xmm4

    vaddsd %xmm0, %xmm1, %xmm5
    vaddsd %xmm5, %xmm2, %xmm5
    vaddsd %xmm5, %xmm3, %xmm5
    vaddsd %xmm5, %xmm4, %xmm5
    vmulsd %xmm5, %xmm15, %xmm5
    vmovsd %xmm5, (%r15, %r11, 8)

    incq %r11
    cmpq %r9, %r11
    jle .Lscalar_loop_\@

.Lrow_done_\@:
    /* Advance to next row */
    addq %r8, %r12
    addq %r8, %r13
    addq %r8, %r14
    addq %r8, %r15
    decq %r10
    jnz .Lrow_loop_\@
.endm

.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    /* Save callee-saved registers */
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */

    /* row_stride = n * 8 (bytes per row) */
    leaq (, %rsi, 8), %r8
    /* ncols = n - 2 (number of interior columns/rows) */
    leaq -2(%rsi), %r9

    /* Broadcast 0.2 to %ymm15 */
    vmovapd factor(%rip), %ymm15

    /* Main time-step loop */
    testq %rdi, %rdi
    jz .Lend

.Ltstep_loop:
    /* Pass 1: A -> B */
    STENCIL_PASS %rdx %rcx
    /* Pass 2: B -> A */
    STENCIL_PASS %rcx %rdx

    decq %rdi
    jnz .Ltstep_loop

.Lend:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

.size jacobi2d, .-jacobi2d
