/* atax.S — y = A^T * (A * x) */

    .text
    .globl atax
    .type atax, @function

atax:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %rbx          /* m */
    movq    %rsi, %r12          /* n */
    movq    %rdx, %r13          /* A */
    movq    %rcx, %r14          /* x */
    movq    %r8,  %r15          /* y */
    movq    %r9,  %rbp          /* tmp */

    /* -------------------------------------------------- */
    /* Phase 1: tmp = A * x */
    /* for i in 0..m-1: tmp[i] = sum_j A[i*n+j]*x[j]     */
    /* -------------------------------------------------- */
    xorl    %eax, %eax          /* i = 0 */
.L1_outer:
    cmpq    %rbx, %rax
    jge     .L1_done

    /* row_base = i * n  -> rcx */
    imulq   %r12, %rax          /* i * n   (we can use %rax as scratch) */
    movq    %rax, %rcx          /* rcx = i*n */
    /* row pointer = A + rcx*8 */
    leaq    (%r13,%rcx,8), %rdx

    /* j = 0 */
    xorl    %esi, %esi

    /* vector accumulator = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* main 4-wide loop over j */
.L1_vec_loop:
    leaq    4(%rsi), %rdi
    cmpq    %r12, %rdi
    jg      .L1_vec_done        /* if j+4 > n, exit */
    
    vmovupd (%rdx,%rsi,8), %ymm1         /* A[i*n + j .. j+3] */
    vmovupd (%r14,%rsi,8), %ymm2         /* x[j .. j+3]        */
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rsi
    jmp     .L1_vec_loop

.L1_vec_done:
    /* scalar tail for remaining j (0..3) */
    cmpq    %r12, %rsi
    jge     .L1_tail_done

.L1_tail:
    movsd   (%rdx,%rsi,8), %xmm1   /* A[i*n+j] */
    movsd   (%r14,%rsi,8), %xmm2   /* x[j]      */
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    /* accumulate into low lane of ymm0 */
    incq    %rsi
    cmpq    %r12, %rsi
    jl      .L1_tail

.L1_tail_done:
    /* horizontal sum of ymm0 -> tmp[i] */
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovsd  %xmm0, (%rbp,%rax,8)   /* tmp[i] = sum */

    /* next i */
    incq    %rax
    jmp     .L1_outer

.L1_done:

    /* -------------------------------------------------- */
    /* Phase 2: y = A^T * tmp                              */
    /* for j in 0..n-1: y[j] = sum_i A[i*n+j]*tmp[i]      */
    /* Process 4 columns at a time, scalar over rows.      */
    /* -------------------------------------------------- */

    /* j_block = 0 */
    xorl    %r10d, %r10d        /* r10 = j_block */

.L2_outer:
    cmpq    %r12, %r10
    jge     .L2_done

    /* determine cols_left = min(4, n - j_block) */
    movq    %r12, %r11
    subq    %r10, %r11          /* r11 = n - j_block */
    cmpq    $4, %r11
    jge     .L2_full
    movq    %r11, %r8           /* cols_left < 4 -> use r8 as counter */
    jmp     .L2_cols_known

.L2_full:
    movq    $4, %r8

.L2_cols_known:

    /* zero accumulator vector for 4 columns */
    vxorpd  %ymm5, %ymm5, %ymm5

    /* row loop i = 0 .. m-1 */
    xorl    %eax, %eax          /* i = 0 */

.L2_inner:
    cmpq    %rbx, %rax
    jge     .L2_inner_done

    /* compute address A[i*n + j_block] */
    movq    %rax, %rcx
    imulq   %r12, %rcx          /* i*n */
    addq    %r10, %rcx          /* + j_block */
    leaq    (%r13,%rcx,8), %rdx /* pointer to A[i][j_block] */

    /* load tmp[i] and broadcast to 4 lanes */
    vbroadcastsd (%rbp,%rax,8), %ymm6

    /* if cols_left == 4, do full 4-wide multiply-add */
    cmpq    $4, %r8
    jne     .L2_partial

    /* full vector */
    vmovupd (%rdx), %ymm7       /* A[i][j_block .. +3] */
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    jmp     .L2_inner_next

.L2_partial:
    /* partial: handle remaining columns scalar */
    /* %r8 is cols_left (1..3) */
    xorl    %ecx, %ecx          /* k = 0 */
.L2_partial_loop:
    cmpq    %r8, %rcx
    jge     .L2_partial_done
    movsd   (%rdx,%rcx,8), %xmm1      /* A[i][j_block+k] */
    vmovsd  %xmm6, %xmm6, %xmm2       /* low lane = tmp[i] */
    mulsd   %xmm1, %xmm2
    /* accumulate into ymm5 lane k */
    /* We'll use scalar accumulation on ymm5's individual lanes via
       vaddsd on the lane we need. For simplicity, we keep a separate
       scalar accumulator in xmm3 and add at the end. But easier:
       just use 4 separate scalar accumulators in xmm8-xmm11? 
       Since this is a tail case, we can simply do scalar over columns
       and rows in a separate loop, but here we are already inside the
       row loop. We'll store partial results into y[j_block+k] after
       finishing all rows.*/
    /* Instead of accumulating into ymm5 awkwardly, we handle the
       entire partial column case with a separate simple loop after the
       main vector loop. So we'll just skip the partial logic here
       and use a dedicated scalar tail loop for the last n%4 columns. */

    /* To keep the code simpler and correct, we will not use this
       partial path inside the row loop. Instead, we handle the
       entire tail (n%4 columns) in a separate scalar loop at the end. */
    /* For now, just fall through to next i without doing anything for partial. */
    jmp     .L2_inner_next

.L2_partial_done:
    jmp     .L2_inner_next

.L2_inner_next:
    incq    %rax
    jmp     .L2_inner

.L2_inner_done:

    /* if full 4 columns, store vector */
    cmpq    $4, %r8
    jne     .L2_store_partial

    /* store full ymm5 to y[j_block..j_block+3] */
    vmovupd %ymm5, (%r15,%r10,8)
    jmp     .L2_next_block

.L2_store_partial:
    /* This path should never be reached because we handle partial
       outside this loop. But just in case, do nothing. */

.L2_next_block:
    addq    $4, %r10
    jmp     .L2_outer

.L2_done:

    /* -------------------------------------------------- */
    /* Tail for phase 2: handle n%4 remaining columns      */
    /* (if any) with scalar dot product.                  */
    /* -------------------------------------------------- */
    movq    %r12, %rax
    andq    $3, %rax            /* rax = n % 4 */
    jz      .L_all_done
    movq    %r12, %rcx
    subq    %rax, %rcx          /* start_j = n - (n%4) */

.L_tail_col:
    cmpq    %r12, %rcx
    jge     .L_all_done

    /* sum = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    xorl    %eax, %eax          /* i = 0 */
.L_tail_row:
    cmpq    %rbx, %rax
    jge     .L_tail_row_done

    /* A[i*n + j] */
    movq    %rax, %rdx
    imulq   %r12, %rdx
    addq    %rcx, %rdx
    movsd   (%r13,%rdx,8), %xmm1
    movsd   (%rbp,%rax,8), %xmm2   /* tmp[i] */
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .L_tail_row

.L_tail_row_done:
    movsd   %xmm0, (%r15,%rcx,8)   /* y[j] = sum */
    incq    %rcx
    jmp     .L_tail_col

.L_all_done:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
