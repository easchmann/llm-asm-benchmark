.section .text
.globl syrk
.type syrk, @function

syrk:
    /* Stack frame setup */
    pushq %rbp
    movq %rsp, %rbp

    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Argument mapping (System V AMD64 ABI):
       rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, r8 = C, r9 = A
    */
    movq %rdi, %r12          /* n */
    movq %rsi, %r13          /* m */
    movsd %xmm0, %xmm13      /* alpha (save to callee-saved xmm) */
    movsd %xmm1, %xmm14      /* beta  (save to callee-saved xmm) */
    movq %r8, %r14           /* C */
    movq %r9, %r15           /* A */

    /* Precompute row strides in bytes */
    movq %r12, %rax
    imulq $8, %rax
    movq %rax, %r8           /* C_row_stride = n * 8 */

    movq %r13, %rax
    imulq $8, %rax
    movq %rax, %r9           /* A_row_stride = m * 8 */

    /* Broadcast alpha and beta to XMM registers for vector ops (128-bit = 2 doubles) */
    vmovapd %xmm13, %xmm15   /* xmm15 = alpha (broadcasted later) */
    vmovapd %xmm14, %xmm14   /* xmm14 = beta (already in xmm14) */
    /* Broadcast to 128-bit: duplicate the scalar to both 64-bit lanes */
    vshufpd $0, %xmm13, %xmm13, %xmm13  /* xmm13 = [alpha, alpha] */
    vshufpd $0, %xmm14, %xmm14, %xmm14  /* xmm14 = [beta, beta] */

    /* Outer loop over i */
    xorq %rbx, %rbx              /* i = 0 */
.loop_i:
    cmpq %r12, %rbx
    jge .end_loop_i

    /* Compute base pointers for row i */
    /* C_i = C + i * n * 8 */
    movq %rbx, %rax
    imulq %r8, %rax              /* i * C_row_stride */
    addq %r14, %rax
    movq %rax, %r10              /* r10 = C_i */

    /* A_i = A + i * m * 8 */
    movq %rbx, %rax
    imulq %r9, %rax              /* i * A_row_stride */
    addq %r15, %rax
    movq %rax, %r11              /* r11 = A_i */

    /* Scale lower triangle of row i (j=0..i) by beta */
    /* Process in chunks of 2 doubles (SSE 128-bit) */
    xorq %rcx, %rcx              /* j = 0 */
.scale_loop:
    cmpq %rbx, %rcx
    jg .end_scale_loop

    /* Remaining elements in this row segment: rbx - rcx + 1 */
    movq %rbx, %rax
    subq %rcx, %rax
    incq %rax                    /* count = i - j + 1 */
    cmpq $2, %rax
    jl .scale_scalar

    /* Vector scale: 2 doubles */
    vmovupd (%r10,%rcx,8), %xmm0
    vmulpd %xmm14, %xmm0, %xmm0
    vmovupd %xmm0, (%r10,%rcx,8)
    addq $2, %rcx
    jmp .scale_loop

.scale_scalar:
    /* Scalar cleanup for 1 element */
    testq %rax, %rax
    jz .end_scale_loop
    vmovsd (%r10,%rcx,8), %xmm0
    vmulsd %xmm14, %xmm0, %xmm0  /* xmm14 low 64 bits = beta */
    vmovsd %xmm0, (%r10,%rcx,8)
.end_scale_loop:

    /* Now k-loop: for k=0..m-1 */
    xorq %rcx, %rcx              /* k = 0 */
.loop_k:
    cmpq %r13, %rcx
    jge .end_loop_k

    /* Load A[i,k] and broadcast to 128-bit (2 copies) */
    vmovsd (%r11,%rcx,8), %xmm0
    vshufpd $0, %xmm0, %xmm0, %xmm0   /* xmm0 = [A[i,k], A[i,k]] */

    /* Multiply by alpha: xmm0 = alpha * A[i,k] (2 copies) */
    vmulpd %xmm13, %xmm0, %xmm0

    /* Inner loop over j=0..i */
    xorq %rdx, %rdx              /* j = 0 */
.loop_j:
    cmpq %rbx, %rdx
    jg .end_loop_j

    movq %rbx, %rax
    subq %rdx, %rax
    incq %rax                    /* count = i - j + 1 */
    cmpq $2, %rax
    jl .inner_scalar

    /* Vector: process 2 doubles at a time */
    /* Load C[i, j:j+1] */
    vmovupd (%r10,%rdx,8), %xmm1

    /* Load A[j, k] and A[j+1, k] */
    movq %rdx, %rax
    imulq %r9, %rax              /* j * A_row_stride */
    addq %r15, %rax              /* A_j */
    vmovsd (%rax,%rcx,8), %xmm2  /* A[j, k] */
    addq %r9, %rax               /* A_{j+1} */
    vmovsd (%rax,%rcx,8), %xmm3  /* A[j+1, k] */

    /* Combine into xmm2 = [A[j, k], A[j+1, k]] */
    vunpcklpd %xmm3, %xmm2, %xmm2

    /* Multiply by alpha * A[i,k] */
    vmulpd %xmm0, %xmm2, %xmm2

    /* Accumulate into C */
    vaddpd %xmm2, %xmm1, %xmm1

    /* Store back */
    vmovupd %xmm1, (%r10,%rdx,8)

    addq $2, %rdx
    jmp .loop_j

.inner_scalar:
    /* Scalar for last element if count == 1 */
    testq %rax, %rax
    jz .end_loop_j
    vmovsd (%r10,%rdx,8), %xmm1
    /* Load A[j, k] */
    movq %rdx, %rax
    imulq %r9, %rax
    addq %r15, %rax
    vmovsd (%rax,%rcx,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2   /* xmm0 low 64 bits = alpha*A[i,k] */
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%rdx,8)
.end_loop_j:

    incq %rcx
    jmp .loop_k

.end_loop_k:

    incq %rbx
    jmp .loop_i

.end_loop_i:

    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    popq %rbp
    ret

.size syrk, .-syrk
