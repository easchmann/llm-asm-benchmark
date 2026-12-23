/* gemver.S - AVX2 implementation of the gemver kernel */
/* GNU assembler, AT&T syntax, x86-64 Linux, System V ABI */

#include <sys/asm.h>

.text
.global gemver
.type gemver, @function

gemver:
    /* ---------- Prologue ---------- */
    pushq   %rbx                /* save callee-saved registers */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp           /* space for alpha, beta (16-byte aligned) */

    /* Store alpha (xmm0) and beta (xmm1) on stack */
    movsd   %xmm0, (%rsp)       /* alpha */
    movsd   %xmm1, 8(%rsp)      /* beta */

    /* Move register arguments to callee-saved / convenient registers */
    movq    %rdi, %rbx          /* rbx = n */
    movq    %rsi, %r12          /* r12 = A */
    movq    %rdx, %r13          /* r13 = u1 */
    movq    %rcx, %r14          /* r14 = v1 */
    movq    %r8,  %r15          /* r15 = u2 */
    movq    %r9,  %r10          /* r10 = v2 */

    /* Load stack arguments (after 5 pushes + 16 bytes = 56 bytes from old RSP) */
    movq    56(%rsp), %r8       /* r8  = w */
    movq    64(%rsp), %r9       /* r9  = x */
    movq    72(%rsp), %r11      /* r11 = y */
    movq    80(%rsp), %rdi      /* rdi = z */

    /* Precompute n8 = n * 8 (row stride of A in bytes) */
    movq    %rbx, %rax
    salq    $3, %rax            /* rax = n8 */

    /* ============================================================
     * Step 1: A = A + u1*v1^T + u2*v2^T
     * ============================================================ */
    /* Compute n4 = n & -4 (largest multiple of 4 <= n) */
    movq    %rbx, %rcx
    andq    $-4, %rcx           /* rcx = n4 (used as loop bound) */
    movq    %rcx, %r8           /* save n4 in r8 (free in this step) */

    /* Outer loop over i (rows) */
    xorl    %esi, %esi          /* i = 0 */
    movq    %r12, %rdx          /* rdx = current row pointer = A + i*n8 */

.step1_outer:
    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%r13,%rsi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0   /* ymm0 = u1[i] */
    vmovsd  (%r15,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1   /* ymm1 = u2[i] */

    /* Vectorized inner loop: j = 0 .. n4-1 step 4 */
    xorl    %ecx, %ecx          /* j = 0 */
    cmpq    %r8, %rcx           /* n4 in r8, but rcx is loop counter */
    je      .step1_scalar       /* if n4 == 0 skip vector loop */

.step1_vector:
    /* Load v1[j..j+3] and v2[j..j+3] */
    vmovupd (%r14,%rcx,8), %ymm2
    vmovupd (%r10,%rcx,8), %ymm3

    /* u1[i]*v1 + u2[i]*v2 */
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    /* Load A[i,j..j+3], add, store */
    vmovupd (%rdx,%rcx,8), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jne     .step1_vector

    /* Scalar tail: j = n4 .. n-1 */
.step1_scalar:
    movq    %rbx, %rcx          /* rcx = n */
    subq    %r8, %rcx           /* rcx = n - n4 (remaining elements) */
    jz      .step1_next_row     /* if no remainder, skip */

    /* Use rsi (i) and rdx (row base) still valid */
    /* j starts at n4, so offset = n4*8 */
    movq    %r8, %rdi           /* rdi = n4 (start index) */

.step1_scalar_loop:
    /* Compute u1[i]*v1[j] + u2[i]*v2[j] */
    movsd   (%r14,%rdi,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%r10,%rdi,8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2

    /* A[i,j] += ... */
    movsd   (%rdx,%rdi,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rdx,%rdi,8)

    incq    %rdi
    decq    %rcx
    jne     .step1_scalar_loop

.step1_next_row:
    addq    %rax, %rdx          /* rdx += n8 (next row) */
    incq    %rsi
    cmpq    %rbx, %rsi
    jne     .step1_outer

    /* ============================================================
     * Step 2: x = x + beta*A^T*y + z
     * ============================================================ */
    /* Reload beta from stack */
    movsd   8(%rsp), %xmm1      /* xmm1 = beta */

    /* First: x += z (vectorized) */
    movq    %rbx, %rcx
    andq    $-4, %rcx           /* n4 */
    movq    %rcx, %r8           /* save n4 in r8 */

    xorl    %esi, %esi          /* i = 0 */
    testq   %r8, %r8
    je      .step2_xz_scalar

.step2_xz_vector:
    vmovupd (%r9,%rsi,8), %ymm0     /* x */
    vmovupd (%rdi,%rsi,8), %ymm1    /* z */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rsi,8)     /* x += z */
    addq    $4, %rsi
    cmpq    %r8, %rsi
    jne     .step2_xz_vector

.step2_xz_scalar:
    movq    %rbx, %rcx
    subq    %r8, %rcx           /* remainder count */
    jz      .step2_aty
    movq    %r8, %rsi           /* start index = n4 */

.step2_xz_scalar_loop:
    movsd   (%r9,%rsi,8), %xmm0
    addsd   (%rdi,%rsi,8), %xmm0
    movsd   %xmm0, (%r9,%rsi,8)
    incq    %rsi
    decq    %rcx
    jne     .step2_xz_scalar_loop

    /* Now: x += beta * A^T * y */
    /* We iterate over rows j of A (which are columns of A^T) */
    /* For each row j: factor = beta * y[j], then x += factor * A[j,:] */

.step2_aty:
    /* Recompute n4 (r8 still holds it) */
    movq    %rbx, %rsi          /* rsi = n (outer loop bound) */
    xorq    %rcx, %rcx          /* j = 0 */
    movq    %r12, %rdx          /* rdx = A (row pointer) */

.step2_aty_outer:
    /* factor = beta * y[j] */
    vmovsd  (%r11,%rcx,8), %xmm0    /* y[j] */
    mulsd   %xmm1, %xmm0            /* beta * y[j] */
    vbroadcastsd %xmm0, %ymm0       /* ymm0 = factor */

    /* Vector inner loop over i (columns) */
    xorl    %esi, %esi          /* i = 0 */
    testq   %r8, %r8
    je      .step2_aty_scalar

.step2_aty_vector:
    vmovupd (%rdx,%rsi,8), %ymm1    /* A[j, i..i+3] */
    vmulpd  %ymm0, %ymm1, %ymm1     /* factor * A */
    vmovupd (%r9,%rsi,8), %ymm2     /* x[i..i+3] */
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rsi,8)     /* x += ... */
    addq    $4, %rsi
    cmpq    %r8, %rsi
    jne     .step2_aty_vector

.step2_aty_scalar:
    movq    %rbx, %rsi
    subq    %r8, %rsi           /* remainder count */
    jz      .step2_aty_next_row
    movq    %r8, %rdi           /* start index = n4 */

.step2_aty_scalar_loop:
    movsd   (%rdx,%rdi,8), %xmm2    /* A[j, i] */
    mulsd   %xmm0, %xmm2
    addsd   (%r9,%rdi,8), %xmm2
    movsd   %xmm2, (%r9,%rdi,8)
    incq    %rdi
    decq    %rsi
    jne     .step2_aty_scalar_loop

.step2_aty_next_row:
    addq    %rax, %rdx          /* next row of A */
    incq    %rcx
    cmpq    %rbx, %rcx
    jne     .step2_aty_outer

    /* ============================================================
     * Step 3: w = w + alpha * A * x
     * ============================================================ */
    /* Reload alpha from stack */
    movsd   (%rsp), %xmm0       /* xmm0 = alpha */

    /* Recompute n4 (can reuse rdi which held z, no longer needed) */
    movq    %rbx, %rdi
    andq    $-4, %rdi           /* rdi = n4 */

    /* Outer loop over i (rows of A) */
    xorq    %rsi, %rsi          /* i = 0 */
    movq    %r12, %rdx          /* rdx = A row pointer */

.step3_outer:
    /* Zero accumulators */
    vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator */
    vxorpd  %xmm4, %xmm4, %xmm4     /* scalar remainder accumulator */

    /* Vector inner loop: j = 0 .. n4-1 step 4 */
    xorl    %ecx, %ecx
    testq   %rdi, %rdi
    je      .step3_scalar

.step3_vector:
    vmovupd (%rdx,%rcx,8), %ymm2    /* A[i, j..j+3] */
    vmovupd (%r9,%rcx,8), %ymm3     /* x[j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rcx
    cmpq    %rdi, %rcx
    jne     .step3_vector

    /* Scalar tail: j = n4 .. n-1 */
.step3_scalar:
    movq    %rbx, %rcx
    subq    %rdi, %rcx            /* remainder count */
    jz      .step3_hsum
    movq    %rdi, %r8             /* start index = n4 */

.step3_scalar_loop:
    movsd   (%rdx,%r8,8), %xmm2   /* A[i, j] */
    mulsd   (%r9,%r8,8), %xmm2
    addsd   %xmm2, %xmm4
    incq    %r8
    decq    %rcx
    jne     .step3_scalar_loop

    /* Horizontal sum of ymm1 */
.step3_hsum:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   /* xmm1[0] = sum of 4 elements */

    /* Add scalar remainder */
    addsd   %xmm4, %xmm1

    /* Multiply by alpha */
    mulsd   %xmm0, %xmm1

    /* w[i] += result */
    movsd   (%r8,%rsi,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8,%rsi,8)

    /* Next row */
    addq    %rax, %rdx
    incq    %rsi
    cmpq    %rbx, %rsi
    jne     .step3_outer

    /* ---------- Epilogue ---------- */
    addq    $16, %rsp           /* remove alpha/beta storage */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
