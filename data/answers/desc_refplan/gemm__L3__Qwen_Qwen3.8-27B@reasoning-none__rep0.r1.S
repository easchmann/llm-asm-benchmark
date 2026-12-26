/*
 * gemm: C = alpha * A * B + beta * C
 *
 * A: ni x nk, row-major
 * B: nk x nj, row-major
 * C: ni x nj, row-major
 *
 * System V ABI:
 *   rdi = ni, rsi = nj, rdx = nk
 *   rcx = C, r8 = A, r9 = B
 *   xmm0 = alpha, xmm1 = beta
 */

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    movq    %rdi, %r12        /* r12 = ni */
    movq    %rsi, %r13        /* r13 = nj */
    movq    %rdx, %r14        /* r14 = nk */
    /* rcx = C, r8 = A, r9 = B */

    /* Compute rbx = nj & ~3 (vector columns) */
    movq    %r13, %rbx
    andq    $-4, %rbx

    /* Broadcast beta to ymm5 */
    /* xmm1 = beta. Use vbroadcastsd from memory is tricky since beta is in xmm1.
       We can store beta to a temp on stack, but let's use a register approach.
       Actually, we can use vextractf128 + vpshufd, or simpler:
       movdqa xmm1 to a temporary, then broadcast.
       Or: vmovsd xmm5, xmm1 (but that's not a broadcast)
       Let's use: 
       vextractf128 $1, %ymm1, %xmm5  -- no, we want to broadcast xmm1 to ymm5.
       The cleanest AVX way: vbroadcastsd from a memory location.
       But we have beta in xmm1. Let's store it to the stack.
       
       Actually, we can do:
       vmovsd %xmm1, %xmm5   -- copies lower 64 bits, upper undefined? No, xmm5 upper 64 bits undefined.
       Then we need to replicate. 
       
       Better: use a stack temporary.
       push %xmm1 is not a thing for SSE regs directly in AT&T with GAS? 
       Actually, we can pushq to save xmm? No.
       
       Let's use the stack.
       But we already pushed rbx. Let's allocate space for 2 doubles (16 bytes) for beta and maybe alpha.
       
       Alternative: 
       vmovsd %xmm1, (%rsp)   -- store lower 8 bytes of xmm1 to [rsp]
       vextractf128 $0, %ymm1, %xmm5 -- this doesn't work because ymm1 upper 128 bits undefined? No, xmm1 is 128-bit.
       
       Actually, the simplest is:
       Store beta to stack, vbroadcastsd from stack.
       Store alpha to stack, vbroadcastsd from stack.
       
       Let's do that. We need 16 bytes for beta, 16 bytes for alpha? vbroadcastsd only reads 8 bytes.
       Let's allocate 32 bytes on stack.
    */
    subq    $32, %rsp
    /* Save alpha and beta to stack for broadcast */
    vmovsd  %xmm0, (%rsp)        /* [rsp] = alpha */
    vmovsd  %xmm1, 8(%rsp)       /* [rsp+8] = beta */

    /* Broadcast beta: vbroadcastsd %ymm5, 8(%rsp) */
    vbroadcastsd %ymm5, 8(%rsp)  /* ymm5 = [beta, beta, beta, beta] */
    /* Broadcast alpha: we'll do it later when needed, or here? 
       In the k loop, we need alpha * A[i][k] broadcast. 
       But A[i][k] changes. So we can't pre-broadcast alpha.
       Wait, the plan says: "ymm2 holds the broadcast of alpha * A[i][k]".
       So for each k, we compute s = alpha * A[i][k], then broadcast s to ymm2.
       So we don't need alpha broadcasted once. We need s broadcasted each k.
       So we can keep alpha in xmm0 for scalar, and for vector we compute s then broadcast s.
       But s is a double, so we can vbroadcastsd s from memory? 
       Yes. We'll store s to a stack location and vbroadcastsd it.
       Or, we can use the same technique: compute s in a xmm, store to stack, vbroadcastsd.
       Let's use [rsp+16] for s.
    */

row_loop:
    /* For row i: first scale C row by beta */
    /* Vector part: j < rbx, step 4 */
    testq   %rbx, %rbx
    je      .Lbeta_scalar
.Lbeta_vec:
    vmulpd  %ymm5, (%rcx), %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $32, %rcx
    subq    $4, %rbx
    testq   %rbx, %rbx
    jne     .Lbeta_vec
    /* Restore rbx to original value? No, we need nj & -4 for the rest. 
       Let's use a separate register for the loop counter.
    */
.Lbeta_scalar:
    /* We need to restore rbx. Let's use r15 as the counter for vector part. */
    /* Let me redo this with a separate counter register. */

    /* Actually, let's restart the approach with a cleaner register usage. */

    /* Let me rewrite the whole function with fixes. */

    addq    $32, %rsp
    popq    %rbx
    ret

    .size gemm, .-gemm
