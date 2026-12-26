/* atax.S - AVX2 implementation of A^T * A * x kernel */
/* System V AMD64 ABI: m(RDI), n(RSI), A(RDX), x(RCX), y(R8), tmp(R9) */

.text
.globl  atax
.type   atax,@function
.align  16
atax:
    /* ---------- Prologue: save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- Register assignment ---------- */
    movq    %rdi, %rbx        /* rbx = m (outer loop counter) */
    movq    %rsi, %r12        /* r12 = n (column count) */
    movq    %rdx, %r13        /* r13 = A (base) */
    movq    %rcx, %r14        /* r14 = x (base) */
    movq    %r8,  %r15        /* r15 = y (base) */
    movq    %r9,  %r8         /* r8  = tmp (running pointer) */
    movq    %r13, %r10        /* r10 = current row of A */
    leaq    (,%r12,8), %r11   /* r11 = row_stride = n*8 (bytes) */

    /* ---------- Zero-initialise y[0..n-1] ---------- */
    vxorpd  %ymm0, %ymm0, %ymm0         /* ymm0 = 0 */
    movq    %r12, %rcx
    shrq    $2, %rcx                    /* rcx = n/4 */
    xorq    %rdx, %rdx                  /* rdx = byte offset */
    testq   %rcx, %rcx
    jz      .Ly_zero_scalar
.Ly_zero_vec:
    vmovupd %ymm0, (%r15,%rdx)
    addq    $32, %rdx
    decq    %rcx
    jnz     .Ly_zero_vec
.Ly_zero_scalar:
    movq    %r12, %rcx
    andq    $3, %rcx                    /* rcx = n%4 */
    testq   %rcx, %rcx
    jz      .Ly_zero_done
.Ly_zero_scalar_loop:
    vmovsd  %xmm0, (%r15,%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ly_zero_scalar_loop
.Ly_zero_done:

    /* ============ Outer loop over rows i = 0 .. m-1 ============ */
.outer_loop:
    /* ----- Dot product: tmp[i] = A[i,:] • x ----- */
    vxorpd  %ymm0, %ymm0, %ymm0         /* clear vector accumulator */
    movq    %r12, %rcx
    shrq    $2, %rcx                    /* rcx = n/4 */
    xorq    %rdx, %rdx                  /* byte offset = 0 */
    testq   %rcx, %rcx
    jz      .dot_remainder
.dot_vector_loop:
    vmovupd (%r10,%rdx), %ymm1          /* load 4 doubles from A row */
    vmovupd (%r14,%rdx), %ymm2          /* load 4 doubles from x */
    vmulpd  %ymm2, %ymm1, %ymm1         /* multiply */
    vaddpd  %ymm1, %ymm0, %ymm0         /* accumulate */
    addq    $32, %rdx
    decq    %rcx
    jnz     .dot_vector_loop

.dot_remainder:
    /* Horizontal reduction of ymm0 -> xmm0 (scalar sum) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0    /* xmm0 = low128 + high128 */
    vhaddpd      %xmm0, %xmm0, %xmm0    /* xmm0[0] = sum of 4 elements */

    movq    %r12, %rcx
    andq    $3, %rcx                    /* rcx = n%4 */
    testq   %rcx, %rcx
    jz      .dot_store
.dot_scalar_loop:
    vmovsd  (%r10,%rdx), %xmm1
    vmulsd  (%r14,%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdx
    decq    %rcx
    jnz     .dot_scalar_loop

.dot_store:
    vmovsd  %xmm0, (%r8)                /* store tmp[i] */

    /* ----- Prepare tmp[i] for y-update ----- */
    vmovapd %xmm0, %xmm3                /* copy scalar tmp[i] to xmm3 (low 64 bits) */
    vbroadcastsd %xmm3, %ymm3           /* broadcast tmp[i] to 4 lanes */

    /* ----- Update y: y[:] += A[i,:] * tmp[i] ----- */
    movq    %r12, %rcx
    shrq    $2, %rcx                    /* rcx = n/4 */
    xorq    %rdx, %rdx
    testq   %rcx, %rcx
    jz      .y_remainder
.y_vector_loop:
    vmovupd (%r10,%rdx), %ymm0          /* load A row elements */
    vmovupd (%r15,%rdx), %ymm1          /* load y elements */
    vmulpd  %ymm3, %ymm0, %ymm0         /* scale A by tmp[i] */
    vaddpd  %ymm0, %ymm1, %ymm1         /* y += scaled A */
    vmovupd %ymm1, (%r15,%rdx)          /* store back to y */
    addq    $32, %rdx
    decq    %rcx
    jnz     .y_vector_loop

.y_remainder:
    movq    %r12, %rcx
    andq    $3, %rcx                    /* rcx = n%4 */
    testq   %rcx, %rcx
    jz      .y_done
.y_scalar_loop:
    vmovsd  (%r10,%rdx), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1         /* use preserved tmp[i] from xmm3 */
    vaddsd  (%r15,%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .y_scalar_loop

.y_done:
    addq    %r11, %r10                  /* advance to next row of A */
    addq    $8, %r8                     /* advance tmp pointer */
    decq    %rbx                        /* decrement row counter */
    jnz     .outer_loop

    /* ---------- Epilogue ---------- */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size   atax, .-atax
