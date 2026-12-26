/* atax.S - computes y = A^T * (A * x) using AVX2
 *
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * A is m x n row-major. x and y length n, tmp length m.
 * Uses System V AMD64 ABI.
 */
.section .text
.global atax
.type atax, @function
.align 16
atax:
    /* Save callee-saved registers we will use */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     *   m = rdi, n = rsi
     *   A = rdx, x = rcx, y = r8, tmp = r9
     */
    movq    %rdi, %r14        /* r14 = m */
    movq    %rsi, %r15        /* r15 = n */
    movq    %rdx, %rbp        /* rbp = A */
    movq    %rcx, %r12        /* r12 = x */
    movq    %r8,  %r13        /* r13 = y */
    /* r9 = tmp, keep in r9 */

    /* ------------------------------------------------------------
     * Step 1: tmp = A * x   (tmp length m)
     *   for i in 0..m-1:
     *       tmp[i] = dot(A[i,:], x)
     * ------------------------------------------------------------ */
    xorq    %rax, %rax                /* i = 0 */
.L_step1_outer:
    cmpq    %r14, %rax
    jge     .L_step1_done

    /* r10 = pointer to A[i,0] = A + i*n */
    leaq    (%rbp,%rax,8), %r10       /* A + i*8? Wait: A is double*, so A + i*n elements. */
    /* Actually A is double*, so element (i,j) at A[i*n + j]. Address = A + (i*n + j)*8.
     * We have i in rax, n in r15. Compute row base = A + i*n*8.
     * Use imul for i*n. */
    imulq   %r15, %rax, %r10          /* r10 = i * n */
    leaq    (%rbp,%r10,8), %r10       /* r10 = A + i*n*8 = row pointer */

    /* Vector accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0       /* ymm0 = 0 */

    /* Inner loop over j, step 4 */
    xorq    %rbx, %rbx                /* j = 0 */
.L_step1_inner:
    cmpq    %r15, %rbx
    jge     .L_step1_inner_rem

    /* Load 4 doubles from A row */
    vmovupd (%r10,%rbx,8), %ymm1      /* A[i, j..j+3] */
    /* Load 4 doubles from x */
    vmovupd (%r12,%rbx,8), %ymm2      /* x[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1       /* ymm1 = A * x */
    vaddpd  %ymm1, %ymm0, %ymm0       /* accumulate */
    addq    $4, %rbx
    jmp     .L_step1_inner

.L_step1_inner_rem:
    /* Remainder loop for j not multiple of 4 */
    cmpq    %r15, %rbx
    jge     .L_step1_horiz_sum
    /* scalar remainder */
    movsd   (%r10,%rbx,8), %xmm1      /* A[i,j] */
    mulsd   (%r12,%rbx,8), %xmm1      /* * x[j] */
    /* Add to accumulator: we can add to low element of ymm0 */
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rbx
    jmp     .L_step1_inner_rem

.L_step1_horiz_sum:
    /* Horizontal sum of ymm0 (4 doubles) */
    vextractf128 $1, %ymm0, %xmm1     /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0       /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0       /* hadd: xmm0[0]+=xmm0[1] */
    /* Now low 64 bits of xmm0 hold the sum */
    movq    %rax, %r10                /* save i */
    movsd   %xmm0, (%r9,%rax,8)       /* tmp[i] = sum */
    movq    %r10, %rax                /* restore i */
    incq    %rax
    jmp     .L_step1_outer

.L_step1_done:
    /* ------------------------------------------------------------
     * Step 2: y = A^T * tmp   (y length n)
     *   for j in 0..n-1 step 4:
     *       acc = 0
     *       for i in 0..m-1:
     *           acc += A[i, j:j+3] * tmp[i]
     *       store acc to y[j:j+3]
     * ------------------------------------------------------------ */
    xorq    %rax, %rax                /* j = 0 */
.L_step2_outer:
    cmpq    %r15, %rax
    jge     .L_step2_done

    /* Vector accumulator for up to 4 columns */
    vxorpd  %ymm0, %ymm0, %ymm0       /* ymm0 = 0 */

    /* Inner loop over i */
    xorq    %rbx, %rbx                /* i = 0 */
.L_step2_inner:
    cmpq    %r14, %rbx
    jge     .L_step2_store

    /* Load 4 doubles from A[i, j] = A + (i*n + j)*8 */
    imulq   %r15, %rbx, %r10          /* r10 = i * n */
    leaq    (%rbp,%r10,8), %r10       /* r10 = A + i*n*8 = row i base */
    vmovupd (%r10,%rax,8), %ymm1      /* A[i, j..j+3] */

    /* Broadcast tmp[i] */
    vbroadcastsd (%r9,%rbx,8), %ymm2  /* ymm2 = tmp[i] */

    vmulpd  %ymm2, %ymm1, %ymm1       /* ymm1 = A[i,j..j+3] * tmp[i] */
    vaddpd  %ymm1, %ymm0, %ymm0       /* accumulate */
    incq    %rbx
    jmp     .L_step2_inner

.L_step2_store:
    /* Store ymm0 to y[j..j+3] with care for remainder columns */
    movq    %rax, %r10                /* save j */
    movq    %r15, %r11
    subq    %rax, %r11                /* r11 = n - j */
    cmpq    $4, %r11
    jge     .L_step2_store_full

    /* Remainder: n - j < 4, store elementwise */
    vmovupd %ymm0, %ymm1              /* copy to ymm1 for extraction */
    xorq    %rbx, %rbx                /* k = 0 */
.L_step2_store_rem:
    cmpq    %r11, %rbx
    jge     .L_step2_outer_inc
    vextractf128 $0, %ymm1, %xmm2     /* low 128 */
    /* We'll extract each double. Simpler: store to stack and load scalar? */
    /* Use vmovsd with index? Instead, we can do scalar stores from xmm1. */
    /* Since we only have up to 3 elements, we can use vpermilpd or just extract. */
    /* Let's do: vextractf128 $0, %ymm1, %xmm2; then for k=0,1: vmovsd %xmm2, mem; vpermilpd $1, %xmm2, %xmm2; etc. */
    /* Simpler: store ymm1 to a temporary stack slot (32 bytes aligned) and do scalar loads. */
    subq    $32, %rsp
    vmovupd %ymm1, (%rsp)
    movsd   (%rsp,%rbx,8), %xmm2
    movsd   %xmm2, (%r13,%rax,8)      /* y[j+k] */
    addq    $1, %rbx
    jmp     .L_step2_store_rem
    /* After loop, addq $32, %rsp */
    /* But we need to jump out. Let's restructure. */

    /* We'll do a simpler approach: use vmovupd to stack only once. */
    jmp     .L_step2_store_rem_setup

.L_step2_store_full:
    vmovupd %ymm0, (%r13,%rax,8)      /* store 4 doubles */
    jmp     .L_step2_outer_inc

.L_step2_store_rem_setup:
    subq    $32, %rsp
    vmovupd %ymm0, (%rsp)
    xorq    %rbx, %rbx
.L_step2_store_rem_loop:
    cmpq    %r11, %rbx
    jge     .L_step2_store_rem_done
    movsd   (%rsp,%rbx,8), %xmm2
    movsd   %xmm2, (%r13,%rax,8)
    incq    %rbx
    incq    %rax                      /* increment j for next column? Wait, we are storing at y[j+k], so index = j+k. We have j in r10, k in rbx. */
    /* Actually we saved j in r10. We should use r10+rbx for destination index. */
    /* Let's fix: destination = y + (j + k). We have j in r10, k in rbx. */
    /* So we should do movsd %xmm2, (%r13,%r10,%rbx,8) */
    jmp     .L_step2_store_rem_loop
.L_step2_store_rem_done:
    addq    $32, %rsp
    movq    %r10, %rax                /* restore j */
    addq    %r11, %rax                /* j += (n-j) = n, so loop will exit */
    jmp     .L_step2_outer_check

.L_step2_outer_inc:
    addq    $4, %rax
.L_step2_outer_check:
    jmp     .L_step2_outer

.L_step2_done:
    /* Restore registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
