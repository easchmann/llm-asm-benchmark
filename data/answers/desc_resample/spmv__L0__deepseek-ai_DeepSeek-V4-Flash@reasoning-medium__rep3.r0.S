/* spmv - sparse matrix-vector product in CSR format */
.text
.globl spmv

spmv:
    /* Save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into callee-saved/scratch registers */
    movq    %rdi, %r12          /* r12 = nrows */
    movq    %rdx, %r13          /* r13 = rowptr */
    movq    %rcx, %r14          /* r14 = col */
    movq    %r8,  %r15          /* r15 = val */
    movq    %r9,  %r10          /* r10 = x */
    movq    16(%rbp), %rbx      /* rbx = y */

    xorq    %r11, %r11          /* r11 = i = 0 */

.Lrow_loop:
    cmpq    %r12, %r11
    jge     .Ldone

    /* Compute start = rowptr[i], end = rowptr[i+1], count = end - start */
    leaq    (%r13,%r11,8), %rdx
    movq    (%rdx), %rcx        /* rcx = start */
    movq    8(%rdx), %r8        /* r8  = end */
    movq    %r8, %r9
    subq    %rcx, %r9           /* r9  = count */

    /* If empty row, set y[i]=0 and continue */
    testq   %r9, %r9
    jz      .Lzero_y

    /* Initialize scalar sum = 0.0 */
    xorpd   %xmm0, %xmm0

    /* Set loop counter k = start */
    movq    %rcx, %rsi

    /* If count < 4, skip vector processing */
    cmpq    $4, %r9
    jl      .Lremainder

    /* ---------- Vector part: process 4 elements at a time ---------- */
    vxorpd  %ymm0, %ymm0, %ymm0   /* ymm0 = 0.0 (accumulator for 4 lanes) */

    /* Compute end_vec = start + (count & -4) */
    movq    %r9, %rax
    andq    $-4, %rax
    addq    %rcx, %rax            /* rax = end_vec (exclusive) */

    cmpq    %rax, %rsi
    jge     .Lvec_done

.Lvec_loop:
    /* Load 4 val[k..k+3] */
    vmovupd (%r15,%rsi,8), %ymm1

    /* Load 4 col indices (longs) */
    vmovdqu (%r14,%rsi,8), %ymm2

    /* Set mask to all ones */
    vpcmpeqd %ymm3, %ymm3, %ymm3

    /* Gather x[col[k]..] using 64-bit indices */
    vgatherqpd %ymm3, (%r10,%ymm2,8), %ymm4

    /* Multiply and accumulate */
    vmulpd  %ymm1, %ymm4, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rsi
    cmpq    %rax, %rsi
    jl      .Lvec_loop

.Lvec_done:
    /* Reduce 4‑lane sum to scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   /* xmm0[0] = sum of all four */

    /* Fall through to remainder (if any) */

.Lremainder:
    /* Scalar loop for the remaining elements */
    movq    %r8, %rax             /* rax = end */
    cmpq    %rax, %rsi
    jge     .Lstore_y

.Lremainder_loop:
    movsd   (%r15,%rsi,8), %xmm1  /* val[k] */
    movq    (%r14,%rsi,8), %rdx   /* col[k] */
    movsd   (%r10,%rdx,8), %xmm2  /* x[col[k]] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rsi
    cmpq    %rax, %rsi
    jl      .Lremainder_loop

.Lstore_y:
    movsd   %xmm0, (%rbx,%r11,8)  /* y[i] = sum */
    incq    %r11
    jmp     .Lrow_loop

.Lzero_y:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbx,%r11,8)
    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leave
    ret
