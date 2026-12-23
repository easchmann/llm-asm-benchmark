/* gesummv.S - AVX2 implementation of gesummv */
/* Computes y = alpha * A * x + beta * B * x, with tmp = A * x as intermediate */

.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Allocate stack space for alpha (8 bytes) and beta (8 bytes) */
    subq    $16, %rsp
    vmovsd  %xmm0, (%rsp)       /* save alpha */
    vmovsd  %xmm1, 8(%rsp)      /* save beta */

    /* ---- Parameter setup ---- */
    /* RDI = n, XMM0 = alpha, XMM1 = beta, RSI = A, RDX = B, RCX = tmp, R8 = x, R9 = y */
    movq    %rdi, %r10            /* r10 = n (outer loop counter) */
    leaq    (,%r10,8), %r12       /* r12 = n*8 (row stride in bytes) */
    movq    %rdx, %rbx
    subq    %rsi, %rbx            /* rbx = B - A (constant offset) */

    /* x_end_vec = x + (n & ~3) * 8 */
    movq    %r10, %rax
    andq    $-4, %rax
    leaq    (%r8,%rax,8), %r13    /* r13 = x_end_vec */

    /* x_end = x + n * 8 */
    leaq    (%r8,%r10,8), %r14    /* r14 = x_end */

    xorq    %r11, %r11            /* r11 = row_offset = 0 */

    /* tmp_ptr in %rcx, y_ptr in %r9, A_base in %rsi, B_base in %rdx, x_base in %r8 */

    /* ---- Outer loop over rows ---- */
outer_loop:
    /* Set up pointers for this row */
    leaq    (%rsi,%r11), %rdi     /* rdi = A_row_ptr = A + row_offset */
    movq    %r8, %rax             /* rax = x_ptr */

    /* Zero vector accumulators (4 doubles each) */
    vxorpd  %ymm0, %ymm0, %ymm0   /* tmp_acc */
    vxorpd  %ymm1, %ymm1, %ymm1   /* y_acc */

    /* ---- Vectorized inner loop (4 doubles per iteration) ---- */
vector_loop:
    cmpq    %r13, %rax
    jae     vector_done

    vmovupd (%rdi), %ymm2         /* load 4 elements from A row */
    vmovupd (%rdi,%rbx), %ymm3    /* load 4 elements from B row */
    vmovupd (%rax), %ymm4         /* load 4 elements from x */

    vmulpd  %ymm4, %ymm2, %ymm2   /* A * x */
    vaddpd  %ymm2, %ymm0, %ymm0   /* tmp_acc += A*x */

    vmulpd  %ymm4, %ymm3, %ymm3   /* B * x */
    vaddpd  %ymm3, %ymm1, %ymm1   /* y_acc += B*x */

    addq    $32, %rdi             /* advance A_row_ptr by 4*8 */
    addq    $32, %rax             /* advance x_ptr by 4*8 */
    jmp     vector_loop

vector_done:
    /* ---- Remainder loop (1-3 elements) ---- */
    cmpq    %r14, %rax
    jae     remainder_done

remainder_loop:
    vmovsd  (%rdi), %xmm4         /* A element */
    vmovsd  (%rdi,%rbx), %xmm5    /* B element */
    vmovsd  (%rax), %xmm6         /* x element */

    vmulsd  %xmm6, %xmm4, %xmm4   /* A * x */
    vmulsd  %xmm6, %xmm5, %xmm5   /* B * x */

    vaddsd  %xmm4, %xmm0, %xmm0   /* accumulate into lane 0 of tmp_acc */
    vaddsd  %xmm5, %xmm1, %xmm1   /* accumulate into lane 0 of y_acc */

    addq    $8, %rdi
    addq    $8, %rax
    cmpq    %r14, %rax
    jb      remainder_loop

remainder_done:
    /* ---- Horizontal reduction of vector accumulators ---- */
    /* tmp_acc (ymm0) -> scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   /* xmm0[63:0] = sum of 4 lanes */

    /* y_acc (ymm1) -> scalar in xmm1 */
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   /* xmm1[63:0] = sum of 4 lanes */

    /* ---- Final computation: y_i = alpha * tmp_i + beta * y_i ---- */
    /* Store tmp_i */
    vmovsd  %xmm0, (%rcx)         /* tmp[i] = tmp_i */

    /* alpha and beta are at (%rsp) and 8(%rsp) */
    vmulsd  (%rsp), %xmm0, %xmm0   /* alpha * tmp_i */
    vmulsd  8(%rsp), %xmm1, %xmm1  /* beta * y_i */
    vaddsd  %xmm1, %xmm0, %xmm0    /* y_i = alpha*tmp_i + beta*y_i */

    /* Store y_i */
    vmovsd  %xmm0, (%r9)          /* y[i] = y_i */

    /* ---- Advance to next row ---- */
    addq    $8, %rcx              /* tmp_ptr++ */
    addq    $8, %r9               /* y_ptr++ */
    addq    %r12, %r11            /* row_offset += n*8 */
    decq    %r10                  /* decrement row counter */
    jnz     outer_loop

    /* ---- Restore stack and callee-saved registers ---- */
    addq    $16, %rsp
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
