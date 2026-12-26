/* atax.s - AVX2 implementation of atax */
/* Computes y = A^T * (A * x) using temporary vector tmp */

.section .text
.balign 32
.globl atax
.type atax, @function

atax:
    /* Prologue: save callee-saved registers (6 registers = 48 bytes, maintains 16-byte alignment) */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Copy arguments to callee-saved registers */
    movq    %rsi, %r12          /* R12 = n (column count) */
    movq    %rdx, %r13          /* R13 = A base address */
    movq    %rcx, %r14          /* R14 = x base address */
    movq    %r8,  %r15          /* R15 = y base address */
    movq    %r9,  %r11          /* R11 = tmp base address (current tmp pointer) */
    movq    %r13, %r10          /* R10 = current row pointer (starts at A) */

    /* Compute row stride in bytes: RBX = n * 8 */
    leaq    (,%r12,8), %rbx     /* RBX = n * 8 */

    /* Compute n_vec = n & ~3 (largest multiple of 4 <= n) for vector loop bounds */
    movq    %r12, %rcx
    andq    $-4, %rcx           /* RCX = n_vec */

    /* ============================================================
     * Zero y vector (length n)
     * ============================================================ */
    vxorpd  %ymm0, %ymm0, %ymm0         /* YMM0 = 0.0 (4 doubles) */
    xorq    %rax, %rax                  /* RAX = index j = 0 */

.L_y_zero_vec:
    cmpq    %rcx, %rax
    jge     .L_y_zero_scalar            /* if j >= n_vec, go to scalar */
    vmovupd %ymm0, (%r15,%rax,8)        /* store 4 zeros to y[j] */
    addq    $4, %rax
    jmp     .L_y_zero_vec

.L_y_zero_scalar:
    cmpq    %r12, %rax
    jge     .L_y_zero_done
    vmovsd  %xmm0, (%r15,%rax,8)        /* store 1 zero to y[j] */
    incq    %rax
    jmp     .L_y_zero_scalar

.L_y_zero_done:

    /* ============================================================
     * Outer loop over rows i = 0 .. m-1 (counter in RDI = m)
     * ============================================================ */
    testq   %rdi, %rdi
    jz      .L_outer_done               /* if m == 0, skip (but m >= 1 per spec) */

.L_outer_loop:
    /* ---------- Compute tmp[i] = dot(row_A, x) ---------- */
    vxorpd  %ymm0, %ymm0, %ymm0         /* YMM0 = accumulator for dot product */
    xorq    %rax, %rax                  /* RAX = inner index j = 0 */

    /* Vectorized dot product (4 doubles per iteration) */
.L_dot_vec:
    cmpq    %rcx, %rax
    jge     .L_dot_hsum                 /* if j >= n_vec, go to horizontal sum */
    vmovupd (%r10,%rax,8), %ymm1        /* load 4 doubles from row_A */
    vmovupd (%r14,%rax,8), %ymm2        /* load 4 doubles from x */
    vmulpd  %ymm2, %ymm1, %ymm1         /* multiply */
    vaddpd  %ymm1, %ymm0, %ymm0         /* accumulate */
    addq    $4, %rax
    jmp     .L_dot_vec

    /* Horizontal sum of YMM0 -> scalar in XMM0 */
.L_dot_hsum:
    vextractf128 $1, %ymm0, %xmm1       /* extract high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0         /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0         /* horizontal add within low 128 */
    /* XMM0 now contains dot product in low 64 bits */

    /* Scalar remainder for n % 4 != 0 */
.L_dot_scalar:
    cmpq    %r12, %rax
    jge     .L_dot_done
    vmovsd  (%r10,%rax,8), %xmm1        /* load row_A[j] */
    vmovsd  (%r14,%rax,8), %xmm2        /* load x[j] */
    vmulsd  %xmm2, %xmm1, %xmm1         /* multiply */
    vaddsd  %xmm1, %xmm0, %xmm0         /* accumulate */
    incq    %rax
    jmp     .L_dot_scalar

.L_dot_done:
    vmovsd  %xmm0, (%r11)               /* store tmp[i] */

    /* ---------- Update y += tmp[i] * row_A ---------- */
    vbroadcastsd %xmm0, %ymm0           /* broadcast tmp[i] to all 4 lanes of YMM0 */
    xorq    %rax, %rax                  /* RAX = j = 0 */

.L_y_vec:
    cmpq    %rcx, %rax
    jge     .L_y_scalar
    vmovupd (%r10,%rax,8), %ymm1        /* load row_A segment */
    vmovupd (%r15,%rax,8), %ymm2        /* load y segment */
    vmulpd  %ymm0, %ymm1, %ymm1         /* scale row_A by tmp[i] */
    vaddpd  %ymm1, %ymm2, %ymm2         /* y += scaled row_A */
    vmovupd %ymm2, (%r15,%rax,8)        /* store y */
    addq    $4, %rax
    jmp     .L_y_vec

.L_y_scalar:
    cmpq    %r12, %rax
    jge     .L_y_done
    vmovsd  (%r10,%rax,8), %xmm1        /* load row_A[j] */
    vmulsd  %xmm0, %xmm1, %xmm1         /* scale by tmp[i] (low 64 bits of XMM0) */
    vmovsd  (%r15,%rax,8), %xmm2        /* load y[j] */
    vaddsd  %xmm1, %xmm2, %xmm2         /* y[j] += scaled */
    vmovsd  %xmm2, (%r15,%rax,8)        /* store y[j] */
    incq    %rax
    jmp     .L_y_scalar

.L_y_done:

    /* ---------- Advance to next row ---------- */
    addq    %rbx, %r10                  /* row_A += n*8 */
    addq    $8, %r11                    /* tmp_ptr += 8 */
    decq    %rdi                        /* m-- */
    jnz     .L_outer_loop

.L_outer_done:

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
