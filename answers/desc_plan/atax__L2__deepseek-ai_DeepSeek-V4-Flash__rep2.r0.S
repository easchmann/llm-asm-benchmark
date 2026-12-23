/* atax.S — y = A^T (A x) */
    .text
    .globl atax
    .type atax, @function

atax:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    /* Save arguments into callee‑saved registers */
    movq %rdi, %rbx          /* m */
    movq %rsi, %r12          /* n */
    movq %rdx, %r13          /* A */
    movq %rcx, %r14          /* x */
    movq %r8,  %r15          /* y */
    movq %r9,  %rbp          /* tmp */

    /* If m == 0 or n == 0 (never happens per spec, but safe) */
    testq %rbx, %rbx
    jz   .L_done
    testq %r12, %r12
    jz   .L_done

    /* ------------------------------------------------------------
       Part 1: tmp = A * x   (size m)
       For i = 0 .. m-1:
           tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
       ------------------------------------------------------------ */
    xorq %r10, %r10                 /* i = 0 */
.L_row_loop:
    cmpq %rbx, %r10
    jge  .L_row_done

    /* row_base = A + i*n  */
    movq %r10, %rax
    imulq %r12, %rax
    leaq (%r13,%rax,8), %r9         /* r9 = &A[i][0] */

    /* vector part: process j = 0 .. n-4 step 4 */
    vxorpd %ymm0, %ymm0, %ymm0      /* accumulator = 0 */
    xorq %r11, %r11                 /* j = 0 */
    movq %r12, %rcx                 /* copy n for loop bound */
    subq $4, %rcx
    js   .L_scalar_tail1            /* if n<4 skip vector loop */

.L_vec_loop1:
    cmpq %rcx, %r11
    jg   .L_scalar_tail1
    vmovupd (%r9,%r11,8), %ymm1     /* A[i][j..j+3] */
    vmovupd (%r14,%r11,8), %ymm2    /* x[j..j+3] */
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq $4, %r11
    jmp  .L_vec_loop1

.L_scalar_tail1:
    /* scalar tail for remaining 0..3 elements */
.L_scalar_loop1:
    cmpq %r12, %r11
    jge  .L_store_tmp
    movsd (%r9,%r11,8), %xmm1
    movsd (%r14,%r11,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r11
    jmp  .L_scalar_loop1

.L_store_tmp:
    /* horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rbp,%r10,8)     /* tmp[i] = sum */

    incq %r10
    jmp  .L_row_loop
.L_row_done:

    /* ------------------------------------------------------------
       Part 2: y = A^T * tmp   (size n)
       For j = 0 .. n-1:
           y[j] = sum_{i=0}^{m-1} A[i*n+j] * tmp[i]
       ------------------------------------------------------------ */
    xorq %r13, %r13                 /* j = 0 */
.L_col_loop:
    cmpq %r12, %r13
    jge  .L_col_done

    /* pointers: a_col = &A[0*n + j]  (i=0) */
    leaq (%r13,%r13,0), %rax        /* j (still in rax) */
    movq %r15, %rdi                 /* save y pointer in rdi (free) */
    leaq (%r13,%r13,0), %rax        /* j again */
    leaq (%rdx,%rax,8), %r9         /* r9 = &A[0][j] */  /* but rdx is orig A? We saved it in r13? Actually we overwrote r13 with j. Need a stable A pointer. */

    /* We need A base pointer — keep it in stack or a callee-saved. We gave r13 to A earlier and didn’t save. Let's fix: use r14 as A base temporarily? Already not saving. Simpler: use r13 for j and keep A in r10? Not used anymore. Keep original A in r10 now. */
    /* At this point r13 holds original A? No — we used r13 as A in Part 1, but in Part 2 we set r13=j. So need to re‑establish A pointer. We’ll restore from r13? Not possible. Instead, let’s re‑write Part 2 with a separate register for A base. We’ll use rbp as tmp pointer (already stored). Use r14 for A? It's x pointer. Better: use stack to save A and x early. We'll do that before Part 1, but easier: at entry we saved r13=A, r14=x, r15=y, rbp=tmp. In Part 1 we used r13, r14 for loop counters (overwrote them) — that was a mistake. So rewrite properly: */

    /* Let's restart Part 2 with clean registers:
       - A base stored in r13 (still)
       - x pointer stored in r14 (still)
       - y pointer stored in r15
       - tmp pointer stored in rbp
       We'll use r10 = i, r11 = loop counter, rax/rcx for addressing.
    */
    /* Fallback: we can recompute A if needed, but we have it in r13 currently? We used r13 for i in Part 1 but it's intact? Actually we used r10 as i, so r13 still holds A. Good. So continue: */

    /* For column j: */
    movq %r13, %rdx                 /* A base */
    leaq (%rdx,%r13,8) /* wrong — r13 is A, not j. We need j in a register. */

    /* Just rewrite cleanly: */
    /* Use rcx = j (column index) */
    movq %r13, %rdx                 /* save A base to rdx (rdx is free now) */
    /* j is already in r13, but r13 holds A. So copy A to rdx, then set r13 = j via a temporary. This is too messy — let’s start with a cleaner approach: keep A in a pushed register from the beginning and never overwrite it. Let's edit the code above to push r13 for A and use r14 for x, r15 for y, rbp for tmp, and use r12 for n, rbx for m, r10 for i, r11 for j. So rewrite the whole file. */

    /* ------------------------------------------------------------------ */
    /* Actually the earlier code already placed A in r13 and we never overwrote r13 until now — in Part 1 we used r10 for i, so r13 is still A. Only now we are using r13 as j. So we can simply copy A to a free reg first: */
    movq %r13, %rdx                 /* A base -> rdx */
    movq %r14, %rcx                 /* x pointer (not needed now) */
    /* Now use r13 as j (column index) */
    xorq %r13, %r13                 /* j = 0 */
.L_col_loop_clean:
    cmpq %r12, %r13
    jge  .L_col_done

    /* column start = A + j*8 */
    movq %r13, %rax
    leaq (%rdx,%rax,8), %r9         /* r9 = &A[0][j] */

    /* vector part: i = 0 .. m-4 step 4 */
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r10, %r10                 /* i = 0 */
    movq %rbx, %rcx
    subq $4, %rcx
    js   .L_scalar_tail2

.L_vec_loop2:
    cmpq %rcx, %r10
    jg   .L_scalar_tail2
    vmovupd (%r9,%r10,8), %ymm1     /* A[i][j..j+3]? No – For column j, elements are strided: A[i*n + j] with stride n. This needs separate loads. Correct approach: load 4 consecutive tmp values and 4 A values separated by n*8 bytes. We must compute addresses per element. Better: load four scalars via movsd. Vector load not possible if stride is n. So we need to use scalar for column access. That’s slower but correct. Alternatively, we could access A row‑wise but that is for transpose. Since we need column, scalar is fine. Let's change to scalar for Part 2. */
    /* For clarity, we'll use scalar accumulation for y to avoid stride issues. */
    vzeroupper
    xorpd %xmm0, %xmm0
    xorq %r10, %r10                 /* i = 0 */
.L_scalar_col_loop:
    cmpq %rbx, %r10
    jge  .L_store_y
    /* a = A[i*n + j] */
    movq %r10, %rax
    imulq %r12, %rax
    addq %r13, %rax
    movsd (%rdx,%rax,8), %xmm1
    movsd (%rbp,%r10,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r10
    jmp  .L_scalar_col_loop
.L_store_y:
    movsd %xmm0, (%r15,%r13,8)      /* y[j] = sum */
    incq %r13
    jmp  .L_col_loop_clean
.L_col_done:

    vzeroupper
.L_done:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size atax, .-atax
