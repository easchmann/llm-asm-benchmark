    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r12      /* ni */
    movq    %rsi, %r13      /* nj */
    movq    %rdx, %r14      /* nk */
    movq    %rcx, %r15      /* C base */
    movq    %r8,  %rbx      /* A base */

    /* ymm5 = broadcast(beta) */
    vpbroadcastq  %xmm1, %ymm5

    /* nj_vec = nj & ~3 */
    movq    %r13, %r14      /* temporarily use r14 for nj_vec? No, we need nk. */
    /* Let's use a different approach. We need nk preserved. */
    /* We'll compute nj_vec and store it in a register. 
       Actually, r14 holds nk. We need a register for nj_vec.
       Let's use r10 (caller-saved) for loop counters, but we need to be careful.
       Actually, the plan said rbx holds nj & -4. But rbx is A base now.
       Let's re-allocate:
       r12 = ni
       r13 = nj
       r14 = nk
       r15 = C
       rbx = A
       We need B. B is in r9 at entry. Let's save B to r10 (caller-saved, but we are in function, so we can use it).
       Wait, r10, r11 are caller-saved. We can use them freely.
       Let's save B to r10.
    */
    movq    %r9,  %r10      /* B base */

    /* Compute nj_vec = nj & -4 */
    movq    %r13, %r11      /* r11 = nj */
    andq    $-4, %r11       /* r11 = nj & -4 */

.Lrow_loop:
    testq   %r12, %r12
    je      .Lrow_end

    /* rcx = current C row, r8 = current A row */
    /* But rcx and r8 were overwritten? No, we saved them.
       Actually, we need pointers to current row.
       Let's use rax for C row pointer, rbp for A row pointer? 
       No, let's use rax and r9 (since B is in r10 now, r9 is free).
       Actually, let's use:
       rax = C row pointer
       r9  = A row pointer
       r10 = B base (saved)
       r11 = nj & -4 (computed once)
    */
    movq    %r15, %rax      /* rax = C row start */
    movq    %rbx, %r9       /* r9 = A row start */

    /* --- Scale C row by beta --- */
    /* Vector part: 4 doubles at a time */
    movq    %r11, %rcx      /* rcx = nj & -4, count of columns to process in vector chunks */
    /* Wait, r11 is nj & -4, which is the number of columns. We need to iterate nj/4 times. */
    movq    %r11, %rcx
    shrq    $2, %rcx        /* rcx = (nj & -4) / 4 = number of 4-double chunks */
    testq   %rcx, %rcx
    je      .Lscal_start

.Lscale_vec:
    vmulpd  (%rax), %ymm5, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    decq    %rcx
    jne     .Lscale_vec

.Lscal_start:
    /* Scalar part for remaining columns */
    movq    %r13, %rcx
    andq    $3, %rcx        /* rcx = nj % 4 */
    testq   %rcx, %rcx
    je      .Lscale_done

.Lscale_scal:
    vmulsd  (%rax), %xmm1, %xmm2
    movsd   %xmm2, (%rax)
    addq    $8, %rax
    decq    %rcx
    jne     .Lscale_scal

.Lscale_done:
    /* Reset rax to C row start for K loop */
    movq    %r15, %rax

    /* --- K loop --- */
    xorl    %eax, %eax      /* k = 0 */
.Lk_loop:
    cmpq    %r14, %rax      /* compare k with nk */
    jge     .Lk_done        /* if k >= nk, exit */

    /* Compute s = alpha * A[i][k] */
    /* A[i][k] is at A + i*nk + k. 
       Current A row is at r9. So A[i][k] is at r9 + 8*k.
    */
    leaq    (,%rax,8), %rcx  /* rcx = 8*k */
    addq    %r9, %rcx        /* rcx = A row start + 8*k */
    movsd   (%rcx), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2  /* xmm2 = alpha * A[i][k] */
    vpbroadcastq  %xmm2, %ymm2   /* ymm2 = broadcast(s) */

    /* B row k starts at B + k*nj. 
       B base is in r10. 
       Let r13 = B row pointer for this k.
    */
    leaq    (,%rax,8), %rcx  /* rcx = 8*k */
    movq    %r13, %r14      /* temporarily save nj? No, r14 is nk. 
                                We need to compute B row start.
                                B row start = r10 + 8*k*nj.
                                We can compute 8*nj once.
    */
    /* Let's precompute stride for B rows: 8*nj */
    /* We'll do it before the K loop. */
    /* Actually, let's just compute it inside for simplicity, but that's slow.
       Better to precompute.
    */
    /* Let's restart the K loop setup properly. */
    jmp     .Lk_loop_fixed  /* Jump to a fixed version */

.Lk_done:
    /* --- Advance to next row --- */
    /* C row advances by nj*8 */
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %r15      /* r15 = C base for next row */
    /* A row advances by nk*8 */
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %rbx      /* rbx = A base for next row */
    decq    %r12
    jmp     .Lrow_loop

.Lrow_end:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

/* This is a messy approach. Let me rewrite it cleanly. */
