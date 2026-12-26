.section .rodata
.align 32
.LC0:
    .double 0.2, 0.2, 0.2, 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
.align 16
jacobi2d:
    /* Save callee-saved registers */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Broadcast 0.2 to ymm5 */
    vbroadcastsd .LC0(%rip), %ymm5

    /* Arguments:
       rdi = tsteps
       rsi = n
       rdx = A
       rcx = B
    */

    /* row_stride = n * 8 */
    leaq    (,%rsi,8), %r8

    /* n-2 (interior count) */
    movq    %rsi, %r9
    subq    $2, %r9

    /* vec_limit = n-5 (last j for vector loop) */
    movq    %rsi, %r13
    subq    $5, %r13

    /* Outer loop over tsteps */
    testq   %rdi, %rdi
    jz      .Lend

.Louter:
    /* Two passes per tstep: first B from A, then A from B */
    movq    $2, %r11            /* pass counter */

.Lpass_loop:
    /* Initialize row pointers for i=1:
       base_src in rdx, base_dst in rcx
       src_im1 = base_src
       src_i   = base_src + row_stride
       src_ip1 = base_src + 2*row_stride
       dst_i   = base_dst + row_stride
    */
    movq    %rdx, %rax          /* src_im1 = base_src */
    leaq    (%rdx,%r8), %r14    /* src_i   = base_src + row_stride */
    leaq    (%rdx,%r8,2), %rsi  /* src_ip1 = base_src + 2*row_stride */
    leaq    (%rcx,%r8), %r15    /* dst_i   = base_dst + row_stride */

    movq    $1, %r12            /* i = 1 */
    cmpq    %r12, %r9
    jl      .Lpass_done         /* no interior rows (should not happen for n>=3) */

.Li_loop:
    /* Vectorized j loop */
    movq    $1, %r10            /* j = 1 */
    cmpq    %r10, %r13
    jl      .Lscalar_loop       /* skip vector loop if vec_limit < 1 */

.Lvec_loop:
    /* Load five vectors:
       ymm0 = src_i[j:j+3]
       ymm1 = src_i[j-1:j+2]
       ymm2 = src_i[j+1:j+4]
       ymm3 = src_im1[j:j+3]
       ymm4 = src_ip1[j:j+3]
    */
    vmovupd (%r14,%r10,8), %ymm0
    vmovupd -8(%r14,%r10,8), %ymm1
    vmovupd 8(%r14,%r10,8), %ymm2
    vmovupd (%rax,%r10,8), %ymm3
    vmovupd (%rsi,%r10,8), %ymm4

    /* Sum and multiply by 0.2 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0

    /* Store to dst_i[j:j+3] */
    vmovupd %ymm0, (%r15,%r10,8)

    /* Next vector */
    addq    $4, %r10
    cmpq    %r10, %r13
    jge     .Lvec_loop

.Lscalar_loop:
    /* Scalar remainder loop */
    cmpq    %r10, %r9
    jl      .Li_loop_end

.Lscalar_iter:
    /* Load five scalars */
    vmovsd  (%r14,%r10,8), %xmm0
    vmovsd  -8(%r14,%r10,8), %xmm1
    vmovsd  8(%r14,%r10,8), %xmm2
    vmovsd  (%rax,%r10,8), %xmm3
    vmovsd  (%rsi,%r10,8), %xmm4

    /* Sum and multiply by 0.2 (xmm5 holds 0.2) */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0

    /* Store */
    vmovsd  %xmm0, (%r15,%r10,8)

    incq    %r10
    cmpq    %r10, %r9
    jge     .Lscalar_iter

.Li_loop_end:
    /* Advance to next row */
    incq    %r12
    addq    %r8, %rax
    addq    %r8, %r14
    addq    %r8, %rsi
    addq    %r8, %r15
    cmpq    %r12, %r9
    jge     .Li_loop

.Lpass_done:
    /* Swap base pointers for next pass */
    xchgq   %rdx, %rcx
    decq    %r11
    jnz     .Lpass_loop

    /* Next tstep */
    decq    %rdi
    jnz     .Louter

.Lend:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size jacobi2d, .-jacobi2d
