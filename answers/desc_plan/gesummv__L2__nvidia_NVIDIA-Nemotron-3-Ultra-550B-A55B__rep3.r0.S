.section .text
.global gesummv
.type gesummv, @function

gesummv:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Copy arguments to callee-saved registers */
    movq    %rdi, %r12        /* r12 = n */
    movq    %rsi, %r13        /* r13 = A (base) */
    movq    %rdx, %r14        /* r14 = B (base) */
    movq    %rcx, %rbp        /* rbp = tmp (base) */
    movq    %r8,  %r15        /* r15 = x (base) */
    /* r9 = y (base) kept in r9 */
    /* r8 will be reused as current B row pointer */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd  %xmm0, %ymm0        /* ymm0 = [alpha, alpha, alpha, alpha] */
    vbroadcastsd  %xmm1, %ymm1        /* ymm1 = [beta, beta, beta, beta] */
    /* xmm0 and xmm1 still hold alpha, beta in low 64 bits for scalar mulsd */

    /* Compute row stride in bytes: n * 8 */
    movq    %r12, %r10
    shlq    $3, %r10                /* r10 = n * 8 */

    /* Initialize row pointers */
    movq    %r13, %r11              /* r11 = current A row pointer (starts at A) */
    movq    %r14, %r8               /* r8  = current B row pointer (starts at B) */

    /* Clear outer loop index */
    xorq    %rbx, %rbx              /* rbx = i = 0 */

    /* ================================================================
     * First outer loop: compute tmp[i] = alpha * (A[i,:] dot x)
     * ================================================================ */
.Louter_A:
    /* Clear accumulator ymm2 */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Inner vector loop: j = 0 to n_vec-1 step 4 */
    xorq    %rcx, %rcx              /* rcx = j = 0 */
    movq    %r12, %rax
    andq    $-4, %rax               /* rax = n_vec = n & ~3 */

.Linner_A_vec:
    cmpq    %rax, %rcx
    jge     .Linner_A_vec_end

    /* Load 4 doubles from A[row + j] */
    vmovupd (%r11,%rcx,8), %ymm3
    /* Load 4 doubles from x[j] */
    vmovupd (%r15,%rcx,8), %ymm4
    /* Multiply */
    vmulpd  %ymm4, %ymm3, %ymm5
    /* Accumulate */
    vaddpd  %ymm5, %ymm2, %ymm2

    addq    $4, %rcx
    jmp     .Linner_A_vec

.Linner_A_vec_end:
    /* Horizontal sum of ymm2 -> xmm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd       %xmm3, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2
    /* Result in xmm2[0] */

    /* Scalar remainder loop: j = n_vec to n-1 */
    xorpd   %xmm4, %xmm4            /* xmm4 = 0 for scalar accumulation */

.Linner_A_scalar:
    cmpq    %r12, %rcx
    jge     .Linner_A_scalar_end

    movsd   (%r11,%rcx,8), %xmm5    /* A[i,j] */
    mulsd   (%r15,%rcx,8), %xmm5    /* * x[j] */
    addsd   %xmm5, %xmm4            /* accumulate */
    incq    %rcx
    jmp     .Linner_A_scalar

.Linner_A_scalar_end:
    addsd   %xmm4, %xmm2            /* add scalar remainder to vector sum */

    /* Multiply by alpha */
    mulsd   %xmm0, %xmm2

    /* Store to tmp[i] */
    movsd   %xmm2, (%rbp,%rbx,8)

    /* Advance to next row of A */
    addq    %r10, %r11              /* r11 += stride */

    /* Increment outer loop index */
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Louter_A

    /* ================================================================
     * Second outer loop: compute y[i] = alpha*A[i,:]*x + beta*B[i,:]*x
     * tmp[i] already holds alpha*A[i,:]*x
     * ================================================================ */
    /* Reset row pointer for B (already in r8) and outer index */
    xorq    %rbx, %rbx              /* rbx = i = 0 */

.Louter_B:
    /* Clear accumulator ymm2 */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Inner vector loop over B */
    xorq    %rcx, %rcx              /* rcx = j = 0 */
    movq    %r12, %rax
    andq    $-4, %rax               /* rax = n_vec */

.Linner_B_vec:
    cmpq    %rax, %rcx
    jge     .Linner_B_vec_end

    vmovupd (%r8,%rcx,8), %ymm3     /* Load B[row + j] */
    vmovupd (%r15,%rcx,8), %ymm4    /* Load x[j] */
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    addq    $4, %rcx
    jmp     .Linner_B_vec

.Linner_B_vec_end:
    /* Horizontal sum */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd       %xmm3, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2

    /* Scalar remainder */
    xorpd   %xmm4, %xmm4

.Linner_B_scalar:
    cmpq    %r12, %rcx
    jge     .Linner_B_scalar_end

    movsd   (%r8,%rcx,8), %xmm5
    mulsd   (%r15,%rcx,8), %xmm5
    addsd   %xmm5, %xmm4
    incq    %rcx
    jmp     .Linner_B_scalar

.Linner_B_scalar_end:
    addsd   %xmm4, %xmm2

    /* Multiply by beta */
    mulsd   %xmm1, %xmm2

    /* Add tmp[i] (which is alpha * A[i,:] * x) */
    addsd   (%rbp,%rbx,8), %xmm2

    /* Store to y[i] */
    movsd   %xmm2, (%r9,%rbx,8)

    /* Advance to next row of B */
    addq    %r10, %r8               /* r8 += stride */

    /* Increment outer loop index */
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Louter_B

    /* ================================================================
     * Epilogue: restore callee-saved registers and return
     * ================================================================ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv
