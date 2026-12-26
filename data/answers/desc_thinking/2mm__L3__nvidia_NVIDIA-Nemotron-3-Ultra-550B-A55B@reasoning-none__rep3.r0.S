#include <x86intrin.h> /* for alignment macros if needed, but not used directly */

.text
.balign 32
.globl mm2
.type mm2, @function
mm2:
    /* Save callee-saved registers that we will use */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load arguments (System V AMD64 ABI) */
    /* rdi = ni, rsi = nj, rdx = nk, rcx = nl */
    /* r8 = alpha, r9 = beta */
    /* stack: [rsp+48] = tmp, [rsp+56] = A, [rsp+64] = B, [rsp+72] = C, [rsp+80] = D */
    movq %rdi, %r12        /* r12 = ni */
    movq %rsi, %r13        /* r13 = nj */
    movq %rdx, %r14        /* r14 = nk */
    movq %rcx, %r15        /* r15 = nl */

    /* Broadcast alpha and beta to all lanes of YMM registers */
    vmovsd (%r8), %xmm0    /* load alpha */
    vbroadcastsd %xmm0, %ymm5  /* ymm5 = alpha (4x double) */
    vmovsd (%r9), %xmm1    /* load beta */
    vbroadcastsd %xmm1, %ymm6  /* ymm6 = beta (4x double) */

    /* Load pointers from stack */
    movq 48(%rsp), %r8     /* r8 = tmp (ni x nj) */
    movq 56(%rsp), %r9     /* r9 = A (ni x nk) */
    movq 64(%rsp), %r10    /* r10 = B (nk x nj) */
    movq 72(%rsp), %r11    /* r11 = C (nj x nl) */
    movq 80(%rsp), %rax    /* rax = D (ni x nl) */

    /* ============================================================
     * Step 1: tmp = alpha * (A * B)   [tmp is ni x nj]
     * Loop order: i (ni) -> k (nk) -> j (nj) with vectorization over j (4 doubles)
     * ============================================================ */

    xorq %rbp, %rbp        /* i = 0 */
.loop_i_ab:
    cmpq %r12, %rbp
    jge .done_ab

    /* ptr_A_i = A + i * nk */
    leaq (%r9,%rbp,8), %rdx
    imulq %r14, %rdx       /* rdx = i * nk * 8 */
    addq %r9, %rdx         /* rdx = &A[i*nk] */

    /* ptr_tmp_i = tmp + i * nj */
    leaq (%r8,%rbp,8), %rdi
    imulq %r13, %rdi
    addq %r8, %rdi         /* rdi = &tmp[i*nj] */

    /* Initialize tmp[i][j] = 0 for all j (vectorized) */
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rbx, %rbx        /* j = 0 */
.init_tmp_j:
    cmpq %r13, %rbx
    jge .init_tmp_done
    vmovupd %ymm0, (%rdi,%rbx,8)
    addq $4, %rbx
    jmp .init_tmp_j
.init_tmp_done:

    /* Loop over k */
    xorq %rcx, %rcx        /* k = 0 */
.loop_k_ab:
    cmpq %r14, %rcx
    jge .done_k_ab

    /* Load A[i][k] and broadcast to ymm */
    vmovsd (%rdx,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1   /* ymm1 = A[i][k] */

    /* ptr_B_k = B + k * nj */
    leaq (%r10,%rcx,8), %rsi
    imulq %r13, %rsi
    addq %r10, %rsi         /* rsi = &B[k*nj] */

    /* Vectorized inner loop over j (step 4) */
    xorq %rbx, %rbx        /* j = 0 */
.loop_j_ab_vec:
    cmpq %r13, %rbx
    jge .loop_j_ab_vec_end

    /* Load B[k][j:j+3] */
    vmovupd (%rsi,%rbx,8), %ymm2
    /* Multiply by A[i][k] */
    vmulpd %ymm1, %ymm2, %ymm2
    /* Load current tmp[i][j:j+3] */
    vmovupd (%rdi,%rbx,8), %ymm3
    /* Accumulate */
    vaddpd %ymm2, %ymm3, %ymm3
    /* Store back */
    vmovupd %ymm3, (%rdi,%rbx,8)

    addq $4, %rbx
    jmp .loop_j_ab_vec

.loop_j_ab_vec_end:
    /* Remainder loop for j (if nj not multiple of 4) */
    movq %r13, %rbx
    andq $3, %rbx          /* remainder = nj % 4 */
    jz .remainder_done_ab
    negq %rbx              /* negative count for downward loop? better: compute start */
    movq %r13, %rbx
    subq %rbx, %r13        /* no, don't modify r13 */
    /* Simpler: scalar loop from (nj - rem) to nj */
    movq %r13, %rbx
    andq $~3, %rbx         /* j_start = nj & ~3 */
.remainder_loop_ab:
    cmpq %r13, %rbx
    jge .remainder_done_ab
    /* scalar */
    movsd (%rsi,%rbx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd (%rdi,%rbx,8), %xmm2
    movsd %xmm2, (%rdi,%rbx,8)
    incq %rbx
    jmp .remainder_loop_ab
.remainder_done_ab:

    incq %rcx
    jmp .loop_k_ab

.done_k_ab:
    /* Scale tmp[i][:] by alpha */
    xorq %rbx, %rbx
.scale_tmp_j_vec:
    cmpq %r13, %rbx
    jge .scale_tmp_j_vec_end
    vmovupd (%rdi,%rbx,8), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rbx,8)
    addq $4, %rbx
    jmp .scale_tmp_j_vec
.scale_tmp_j_vec_end:
    /* remainder scale */
    movq %r13, %rbx
    andq $~3, %rbx
.scale_tmp_j_rem:
    cmpq %r13, %rbx
    jge .scale_tmp_done
    movsd (%rdi,%rbx,8), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%rdi,%rbx,8)
    incq %rbx
    jmp .scale_tmp_j_rem
.scale_tmp_done:

    incq %rbp
    jmp .loop_i_ab

.done_ab:

    /* ============================================================
     * Step 2: D = beta * D + tmp * C   [D is ni x nl]
     * Loop order: i (ni) -> j (nj) -> l (nl) with vectorization over l (4 doubles)
     * ============================================================ */

    /* First, scale D by beta (vectorized over l for each i) */
    xorq %rbp, %rbp        /* i = 0 */
.scale_D_i:
    cmpq %r12, %rbp
    jge .scale_D_done

    /* ptr_D_i = D + i * nl */
    leaq (%rax,%rbp,8), %rdi
    imulq %r15, %rdi
    addq %rax, %rdi         /* rdi = &D[i*nl] */

    xorq %rbx, %rbx        /* l = 0 */
.scale_D_l_vec:
    cmpq %r15, %rbx
    jge .scale_D_l_vec_end
    vmovupd (%rdi,%rbx,8), %ymm0
    vmulpd %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rbx,8)
    addq $4, %rbx
    jmp .scale_D_l_vec
.scale_D_l_vec_end:
    movq %r15, %rbx
    andq $~3, %rbx
.scale_D_l_rem:
    cmpq %r15, %rbx
    jge .scale_D_i_next
    movsd (%rdi,%rbx,8), %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, (%rdi,%rbx,8)
    incq %rbx
    jmp .scale_D_l_rem
.scale_D_i_next:
    incq %rbp
    jmp .scale_D_i
.scale_D_done:

    /* Now accumulate tmp * C into D */
    /* tmp is ni x nj, C is nj x nl, D is ni x nl */
    /* Loop: i -> j -> l (vectorized) */
    xorq %rbp, %rbp        /* i = 0 */
.loop_i_acc:
    cmpq %r12, %rbp
    jge .done_acc

    /* ptr_tmp_i = tmp + i * nj */
    leaq (%r8,%rbp,8), %rsi
    imulq %r13, %rsi
    addq %r8, %rsi         /* rsi = &tmp[i*nj] */

    /* ptr_D_i = D + i * nl */
    leaq (%rax,%rbp,8), %rdi
    imulq %r15, %rdi
    addq %rax, %rdi         /* rdi = &D[i*nl] */

    /* Loop over j */
    xorq %rcx, %rcx        /* j = 0 */
.loop_j_acc:
    cmpq %r13, %rcx
    jge .done_j_acc

    /* Load tmp[i][j] and broadcast */
    vmovsd (%rsi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1   /* ymm1 = tmp[i][j] */

    /* ptr_C_j = C + j * nl */
    leaq (%r11,%rcx,8), %rdx
    imulq %r15, %rdx
    addq %r11, %rdx         /* rdx = &C[j*nl] */

    /* Vectorized inner loop over l (step 4) */
    xorq %rbx, %rbx        /* l = 0 */
.loop_l_acc_vec:
    cmpq %r15, %rbx
    jge .loop_l_acc_vec_end

    /* Load C[j][l:l+3] */
    vmovupd (%rdx,%rbx,8), %ymm2
    /* Multiply by tmp[i][j] */
    vmulpd %ymm1, %ymm2, %ymm2
    /* Load D[i][l:l+3] */
    vmovupd (%rdi,%rbx,8), %ymm3
    /* Accumulate */
    vaddpd %ymm2, %ymm3, %ymm3
    /* Store back */
    vmovupd %ymm3, (%rdi,%rbx,8)

    addq $4, %rbx
    jmp .loop_l_acc_vec

.loop_l_acc_vec_end:
    /* Remainder loop for l */
    movq %r15, %rbx
    andq $~3, %rbx
.remainder_loop_acc:
    cmpq %r15, %rbx
    jge .remainder_done_acc
    movsd (%rdx,%rbx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd (%rdi,%rbx,8), %xmm2
    movsd %xmm2, (%rdi,%rbx,8)
    incq %rbx
    jmp .remainder_loop_acc
.remainder_done_acc:

    incq %rcx
    jmp .loop_j_acc

.done_j_acc:
    incq %rbp
    jmp .loop_i_acc

.done_acc:

    /* Restore registers and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.size mm2, .-mm2
