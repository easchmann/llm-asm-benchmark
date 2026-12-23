.section .text
.globl trmv
.type trmv, @function
trmv:
    /* Prologue: save callee-saved registers and align stack */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            /* 16-byte stack alignment */

    /* Argument registers (System V AMD64):
     *   rdi = n (long)
     *   rsi = L (const double *)
     *   rdx = x (const double *)
     *   rcx = y (double *)
     */
    movq    %rdi, %rbx          /* rbx = n (callee-saved) */
    movq    %rsi, %r13          /* r13 = L base */
    movq    %rdx, %r12          /* r12 = x base */
    movq    %rcx, %r14          /* r14 = y base */

    /* Precompute row stride in bytes: n * 8 */
    imulq   $4, %rbx, %r15      /* r15 = n * 4 */
    shlq    $1, %r15            /* r15 = n * 8 */

    xorq    %rax, %rax          /* rax = i (outer loop index) */
    movq    %r13, %rsi          /* rsi = current row pointer (L + i*n) */

.outer_loop:
    cmpq    %rbx, %rax
    jge     .outer_done

    /* Inner loop length = i + 1 */
    movq    %rax, %rcx
    incq    %rcx                /* rcx = remaining elements */

    vxorpd  %ymm0, %ymm0, %ymm0 /* accumulator = 0 */
    xorq    %r8, %r8            /* r8 = j (inner loop index) */

    /* Vectorized loop: process 8 elements per iteration (2x YMM) */
.inner_loop_8:
    cmpq    $8, %rcx
    jl      .inner_loop_4

    vmovupd (%rsi,%r8,8), %ymm1
    vmovupd (%r12,%r8,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0   /* acc += L * x */

    vmovupd 32(%rsi,%r8,8), %ymm1
    vmovupd 32(%r12,%r8,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $8, %r8
    subq    $8, %rcx
    jmp     .inner_loop_8

    /* Vectorized loop: process 4 elements per iteration (1x YMM) */
.inner_loop_4:
    cmpq    $4, %rcx
    jl      .horizontal_sum

    vmovupd (%rsi,%r8,8), %ymm1
    vmovupd (%r12,%r8,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %r8
    subq    $4, %rcx
    jmp     .inner_loop_4

    /* Horizontal sum of YMM accumulator into XMM0 */
.horizontal_sum:
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits (lanes 2,3) */
    vaddpd  %xmm1, %xmm0, %xmm0     /* add high to low -> lanes 0+2, 1+3 */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add -> total sum in low 64 bits */

    /* Scalar remainder loop (1-3 elements) */
.inner_scalar:
    testq   %rcx, %rcx
    jz      .store_result

    movq    %r8, %r9            /* r9 = scalar index */
.scalar_loop:
    vmovsd  (%rsi,%r9,8), %xmm1
    vmovsd  (%r12,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0  /* accumulate in xmm0 */
    incq    %r9
    decq    %rcx
    jnz     .scalar_loop

.store_result:
    vmovsd  %xmm0, (%r14,%rax,8)  /* y[i] = sum */

    /* Next row */
    incq    %rax
    addq    %r15, %rsi          /* rsi += n*8 (next row) */
    jmp     .outer_loop

.outer_done:
    vzeroupper                  /* Clean upper YMM state for ABI */

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmv, .-trmv
