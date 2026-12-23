    .text
    .globl atax
    .type atax, @function
atax:
    /* Save all callee-saved registers we'll use */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     *   %rdi = m
     *   %rsi = n
     *   %rdx = A
     *   %rcx = x
     *   %r8  = y
     *   %r9  = tmp
     */
    movq    %rdi, %rbx          /* rbx = m */
    movq    %rsi, %r12          /* r12 = n */
    movq    %rdx, %r13          /* r13 = A */
    movq    %rcx, %r14          /* r14 = x */
    movq    %r8,  %r15          /* r15 = y */
                               /* %r9  = tmp (keep) */

    /* -------------------------------------------------------
     * Zero out y[0 .. n-1]
     * Use %eax as a track counter, count is %rsi (n copy).
     * ------------------------------------------------------- */

    movq    %r12, %rsi          /* rsi = n */
    movq    %r15, %rdi          /* rdi = y ptr */
    vxorpd  %ymm0, %ymm0, %ymm0 /* zero vector */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* Zero 4 doubles at a time (32 bytes) */
    movq    %rsi, %rax          /* track count in rax */
    cmpq    $4, %rax
    jl      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lzero_vec
.Lzero_tail:
    testq   %rax, %rax
    jz      .Lzero_done
.Lzero_tail_lp:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     .Lzero_tail_lp
.Lzero_done:

    /* -------------------------------------------------------
     * Main loop: for i = 0 .. m-1
     * ------------------------------------------------------- */
    testq   %rbx, %rbx
    jle     .Ldone

    xorq    %rax, %rax          /* i = 0 */

.Lrow_loop:
    /* Compute A_i = A + i*n*8 */
    movq    %rax, %rdi
    imulq   %r12, %rdi          /* rdi = i*n */
    leaq    (%r13, %rdi, 8), %r8   /* r8 = &A[i][0]  (row base) */
                                       /* NOTE: do NOT reuse r8 as y col ptr here */
    /* --- Phase 1: tmp[i] = sum_j A_i[j] * x[j] --- */
    /* Accumulate sum in ymm1 */
    vxorpd  %ymm1, %ymm1, %ymm1 /* acc = 0 */

    movq    %r12, %rsi          /* rsi = n */
    movq    %r8,  %rdi          /* rdi = ptr into A row */
    movq    %r14, %rdx          /* rdx = ptr into x */

    movq    %rsi, %r10          /* r10 = n (track for tail) */
    cmpq    $4, %r10
    jl      .Lp1_tail

.Lp1_vec:
    vmovupd (%rdi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $32, %rdi
    addq    $32, %rdx
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .Lp1_vec

.Lp1_tail:
    testq   %r10, %r10
    jz      .Lp1_reduce
.Lp1_tail_lp:
    vmovsd  (%rdi), %xmm2
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    addq    $8, %rdi
    addq    $8, %rdx
    decq    %r10
    jnz     .Lp1_tail_lp

.Lp1_reduce:
    /* Horizontal reduce of ymm1 (4 doubles) to scalar */
    vextractf128 $1, %ymm1, %xmm2   /* xmm2 = upper 2 */
    vaddpd  %xmm2, %xmm1, %xmm1     /* xmm1 = sum of 4 -> 2 useful */
    vshufpd $1, %xmm1, %xmm1, %xmm2 /* xmm2[0] = xmm1[1] */
    vaddsd  %xmm2, %xmm1, %xmm1     /* xmm1[0] = scalar sum */

    /* Store tmp[i] */
    vmovsd  %xmm1, (%r9, %rax, 8)

    /* Reload A_i = &A[i][0] (since phase 1 overwrote the pointer) */
    movq    %rax, %rdi
    imulq   %r12, %rdi
    leaq    (%r13, %rdi, 8), %rdi   /* rdi = &A[i][0] */

    /* --- Phase 2: for j = 0..n-1: y[j] += A_i[j] * tmp[i] --- */
    vbroadcastsd (%r9, %rax, 8), %ymm1   /* ymm1 = tmp[i] broadcast */
    movq    %r15, %rdx          /* rdx = &y[0] */
    movq    %r12, %rsi          /* rsi = n (count) */

    movq    %rsi, %r10
    cmpq    $4, %r10
    jl      .Lp2_tail

.Lp2_vec:
    vmovupd (%rdi), %ymm2       /* load A_i chunk */
    vmulpd  %ymm2, %ymm1, %ymm3 /* ymm3 = A_i * tmp[i] */
    vaddpd  (%rdx), %ymm3, %ymm3 /* ymm3 += y chunk */
    vmovupd %ymm3, (%rdx)       /* store updated y */
    addq    $32, %rdi
    addq    $32, %rdx
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .Lp2_vec

.Lp2_tail:
    testq   %r10, %r10
    jz      .Lp2_done
.Lp2_tail_lp:
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  (%rdx), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    addq    $8, %rdi
    addq    $8, %rdx
    decq    %r10
    jnz     .Lp2_tail_lp

.Lp2_done:
    incq    %rax                /* i++ */
    cmpq    %rbx, %rax
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
