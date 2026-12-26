.section .text
.balign 32
.globl atax
.type atax, @function
atax:
    /* Prologue: save callee-saved registers */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments (System V AMD64 ABI):
     * rdi = m
     * rsi = n
     * rdx = A (const double*)
     * rcx = x (const double*)
     * r8  = y (double*)
     * r9  = tmp (double*)
     */
    movq %rdi, %r11       /* r11 = m (loop bound) */
    movq %rsi, %r10       /* r10 = n (loop bound) */
    movq %rdx, %r12       /* r12 = A */
    movq %rcx, %r13       /* r13 = x */
    movq %r8,  %r14       /* r14 = y */
    movq %r9,  %r15       /* r15 = tmp */

    /* ---------------------------------------------------------
     * 1) Zero y[0..n-1] using 256-bit stores (4 doubles)
     * --------------------------------------------------------- */
    testq %r10, %r10
    jle   .Lzero_done
    vxorpd %ymm0, %ymm0, %ymm0          /* ymm0 = 0.0 */
    movq %r14, %rdi                     /* rdi = y (running pointer) */
    movq %r10, %rcx                     /* rcx = n (counter) */
.Lzero_y_vec:
    cmpq $4, %rcx
    jl    .Lzero_y_scalar
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rcx
    jmp   .Lzero_y_vec
.Lzero_y_scalar:
    testq %rcx, %rcx
    je    .Lzero_done
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jmp   .Lzero_y_scalar
.Lzero_done:

    /* ---------------------------------------------------------
     * 2) Outer loop over i = 0 .. m-1
     * --------------------------------------------------------- */
    xorq %rax, %rax                     /* rax = i */
.Louter:
    cmpq %r11, %rax
    jge   .Louter_done

    /* Compute base address of row i: A + i*n */
    movq %rax, %rdi
    imulq %r10, %rdi                    /* rdi = i * n */
    leaq (%r12,%rdi,8), %rdi            /* rdi = &A[i*n] */

    /* ---------------------------------------------------------
     * 3) First inner loop: tmp[i] = sum_j A[i*n+j] * x[j]
     * --------------------------------------------------------- */
    vxorpd %ymm1, %ymm1, %ymm1          /* ymm1 = accumulator (4 lanes) */
    xorq %rdx, %rdx                     /* rdx = j */
.Linner1:
    cmpq %r10, %rdx
    jge   .Linner1_done

    /* Check if at least 4 elements remain */
    leaq -4(%r10), %rcx                 /* rcx = n-4 */
    cmpq %rcx, %rdx
    jg    .Linner1_scalar

    /* Vectorized: process 4 doubles per iteration */
    vmovupd (%r13,%rdx,8), %ymm2        /* load x[j..j+3] */
    vmovupd (%rdi,%rdx,8), %ymm3        /* load A[i*n+j..j+3] */
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $4, %rdx
    jmp   .Linner1

.Linner1_scalar:
    /* Scalar cleanup for remaining 0..3 elements */
    vmovsd (%r13,%rdx,8), %xmm2
    vmovsd (%rdi,%rdx,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rdx
    cmpq %r10, %rdx
    jl    .Linner1_scalar

.Linner1_done:
    /* Horizontal sum of ymm1 -> scalar */
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vmovsd %xmm1, (%r15,%rax,8)         /* tmp[i] = sum */

    /* Broadcast tmp[i] to a full ymm register for next loop */
    vbroadcastsd (%r15,%rax,8), %ymm1

    /* ---------------------------------------------------------
     * 4) Second inner loop: y[j] += A[i*n+j] * tmp[i]
     * --------------------------------------------------------- */
    xorq %rdx, %rdx                     /* rdx = j */
.Linner2:
    cmpq %r10, %rdx
    jge   .Linner2_done

    leaq -4(%r10), %rcx                 /* rcx = n-4 */
    cmpq %rcx, %rdx
    jg    .Linner2_scalar

    /* Vectorized: process 4 doubles per iteration */
    vmovupd (%rdi,%rdx,8), %ymm2        /* load A[i*n+j..j+3] */
    vmulpd %ymm1, %ymm2, %ymm2          /* multiply by tmp[i] */
    vaddpd (%r14,%rdx,8), %ymm2, %ymm2  /* y[j..j+3] += ... */
    vmovupd %ymm2, (%r14,%rdx,8)
    addq $4, %rdx
    jmp   .Linner2

.Linner2_scalar:
    /* Scalar cleanup */
    vmovsd (%rdi,%rdx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%r14,%rdx,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r14,%rdx,8)
    incq %rdx
    cmpq %r10, %rdx
    jl    .Linner2_scalar

.Linner2_done:
    incq %rax
    jmp   .Louter

.Louter_done:
    /* Epilogue: restore registers and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size atax, .-atax
