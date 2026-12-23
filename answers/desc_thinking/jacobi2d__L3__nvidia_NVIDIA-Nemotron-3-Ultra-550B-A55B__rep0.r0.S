.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B */
    movq    %rsi, %r12          /* n */
    movq    %rdi, %r13          /* tsteps */
    movq    %rdx, %r14          /* src (A) */
    movq    %rcx, %r15          /* dst (B) */

    /* stride = n * 8 (bytes per row) */
    leaq    (,%r12,8), %r10

    /* Broadcast 0.2 to all lanes of ymm0 */
    vbroadcastsd .LC0(%rip), %ymm0

    /* Check tsteps */
    testq   %r13, %r13
    jz      .Ldone

.Louter_loop:
    /* Two phases per tstep: B from A, then A from B */
    movq    $2, %r11            /* phase counter */

.Lphase_loop:
    /* Set up row pointers for first interior row (i = 1) */
    movq    %r14, %rsi          /* src base */
    addq    %r10, %rsi          /* src_row = src + stride */
    movq    %r14, %rdi          /* src_up = src */
    movq    %r14, %r8
    addq    %r10, %r8
    addq    %r10, %r8           /* src_down = src + 2*stride */
    movq    %r15, %r9
    addq    %r10, %r9           /* dst_row = dst + stride */

    movq    %r12, %rcx
    subq    $2, %rcx            /* rcx = n-2 (number of interior rows) */

    /* Vector loop limit: n-5 (last starting index for a full 4-element vector) */
    movq    %r12, %rdx
    subq    $5, %rdx            /* rdx = n-5 */

.Lrow_loop:
    testq   %rcx, %rcx
    jz      .Lrow_loop_end

    /* Column index j starts at 1 (first interior column) */
    movq    $1, %rbp

    /* Vectorized part (process 4 columns at a time) */
    cmpq    %rdx, %rbp
    jg      .Lcol_remainder

.Lcol_vector_loop:
    /* Load center, left, right, up, down */
    vmovupd (%rsi,%rbp,8), %ymm1        /* center */
    vmovupd -8(%rsi,%rbp,8), %ymm2      /* left (j-1) */
    vmovupd 8(%rsi,%rbp,8), %ymm3       /* right (j+1) */
    vmovupd (%rdi,%rbp,8), %ymm4        /* up */
    vmovupd (%r8,%rbp,8), %ymm5         /* down */

    /* sum = center + left + right + up + down */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store result */
    vmovupd %ymm1, (%r9,%rbp,8)

    addq    $4, %rbp
    cmpq    %rdx, %rbp
    jle     .Lcol_vector_loop

.Lcol_remainder:
    /* Scalar remainder for last 1-3 columns */
    movq    %r12, %rax
    subq    $2, %rax            /* rax = n-2 (last interior column index) */
    cmpq    %rax, %rbp
    jg      .Lrow_next

.Lscalar_loop:
    movsd   (%rsi,%rbp,8), %xmm1        /* center */
    movsd   -8(%rsi,%rbp,8), %xmm2      /* left */
    movsd   8(%rsi,%rbp,8), %xmm3       /* right */
    movsd   (%rdi,%rbp,8), %xmm4        /* up */
    movsd   (%r8,%rbp,8), %xmm5         /* down */

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    mulsd   .LC0(%rip), %xmm1

    movsd   %xmm1, (%r9,%rbp,8)

    incq    %rbp
    cmpq    %rax, %rbp
    jle     .Lscalar_loop

.Lrow_next:
    /* Advance to next row */
    addq    %r10, %rsi
    addq    %r10, %rdi
    addq    %r10, %r8
    addq    %r10, %r9
    decq    %rcx
    jnz     .Lrow_loop

.Lrow_loop_end:
    /* Swap src and dst for next phase */
    movq    %r14, %rax
    movq    %r15, %r14
    movq    %rax, %r15

    decq    %r11
    jnz     .Lphase_loop

    decq    %r13
    jnz     .Louter_loop

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 32
.LC0:
    .double 0.2
