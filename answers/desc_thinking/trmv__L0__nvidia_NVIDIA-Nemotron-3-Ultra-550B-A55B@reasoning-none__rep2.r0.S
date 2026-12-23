.text
.align 16
.globl trmv
.type trmv, @function
trmv:
    /* prologue: save callee‑saved registers we will use */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* arguments (System V AMD64 ABI)            */
    /* rdi = n   (long)                          */
    /* rsi = L   (const double *)                */
    /* rdx = x   (const double *)                */
    /* rcx = y   (double *)                      */

    movq    %rdi, %rbx          /* n  -> rbx */
    movq    %rsi, %rbp          /* L  -> rbp */
    movq    %rdx, %r12          /* x  -> r12 */
    movq    %rcx, %r13          /* y  -> r13 */

    testq   %rbx, %rbx          /* n == 0 ? */
    jle     .Ldone              /* not possible per spec, but safe */

    /*-----------------------------------------------------------
     * Main loop over rows i = 0 .. n-1
     *---------------------------------------------------------*/
    xorl    %r14d, %r14d        /* i = 0 */

.Lrow_loop:
    /*-------------------------------------------------------
     * Vectorised inner loop: j = 0 .. i  (step 4)
     *-----------------------------------------------------*/
    xorpd   %xmm0, %xmm0        /* sum0 = 0 */
    xorpd   %xmm1, %xmm1        /* sum1 = 0 */
    xorpd   %xmm2, %xmm2        /* sum2 = 0 */
    xorpd   %xmm3, %xmm3        /* sum3 = 0 */

    xorl    %r15d, %r15d        /* j = 0 */

    /*-------------------------------------------------------
     * Process 4 elements per iteration while j+3 <= i
     *-----------------------------------------------------*/
    movq    %r14, %rax          /* rax = i */
    subq    $3, %rax            /* rax = i-3 */
    cmpq    %r15, %rax          /* j <= i-3 ? */
    jl      .Lvec_done          /* no, go to remainder */

.Lvec_loop:
    /* load L[i, j .. j+3] : row i starts at rbp + i*n*8 */
    leaq    (%rbp,%r14,8), %rsi                 /* base of row i */
    leaq    (%rsi,%r15,8), %rsi                 /* &L[i][j]      */
    vmovupd (%rsi), %ymm4                       /* 4 doubles     */

    /* load x[j .. j+3] */
    leaq    (%r12,%r15,8), %rdi
    vmovupd (%rdi), %ymm5

    /* multiply & accumulate */
    vmulpd  %ymm5, %ymm4, %ymm4
    vhaddpd %ymm4, %ymm4, %ymm4                 /* hadd adjacent */
    vperm2f128 $0x1, %ymm4, %ymm4, %ymm6        /* swap 128-bit lanes */
    vaddpd  %ymm6, %ymm4, %ymm4                 /* now ymm4 holds 4 partial sums */
    /* extract to xmm0..xmm3 */
    vextractf128 $0, %ymm4, %xmm4
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm4, %xmm0, %xmm0
    vaddpd  %xmm5, %xmm1, %xmm1

    addq    $4, %r15            /* j += 4 */
    cmpq    %r15, %rax
    jge     .Lvec_loop

.Lvec_done:
    /*-------------------------------------------------------
     * Horizontal add of the four xmm accumulators
     *-----------------------------------------------------*/
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /*-------------------------------------------------------
     * Remainder loop for j where j <= i  (scalar)
     *-----------------------------------------------------*/
    cmpq    %r14, %r15          /* j > i ? */
    jg      .Lstore

.Lrem_loop:
    movsd   (%rbp,%r14,8), %xmm4        /* L[i][j] - wrong! */
    /* Correct addressing: L[i*n + j] */
    movsd   (%rbp,%r14,8), %xmm4        /* placeholder, will fix below */
    /* We need base = rbp + i*n*8 */
    leaq    (%rbp,%r14,8), %rsi         /* rsi = &L[i][0] */
    addsd   (%rsi,%r15,8), %xmm0        /* WRONG, we need mul */
    /* Let's redo remainder carefully */
    /* Actually easier: restart remainder with correct addressing */
    jmp     .Lrem_fix

.Lrem_fix:
    /* recompute row base */
    leaq    (%rbp,%r14,8), %rsi         /* rsi = L + i*n  (since n in rbx, but we need i*n) */
    /* Wait: row i starts at L + i*n*8. n is in rbx. */
    /* We have i in r14, n in rbx. Compute i*n once? */
    /* Better: keep row base in a register updated each outer iteration. */
    /* Let's restructure: keep row pointer in r15? But r15 used for j. */
    /* Use r10 for row base. */
    jmp     .Lrestructure

/* 
 * We realize the vector loop addressing was also wrong: 
 * L[i][j] is at L + (i*n + j)*8.
 * We used leaq (%rbp,%r14,8) which is L + i*8, missing *n.
 * Need to multiply i by n. Since n is variable, we must compute i*n each row or maintain pointer.
 * Maintain pointer: start at L, add n*8 each row.
 */

.Lrestructure:
    /* Start over with correct pointer arithmetic. */
    /* rbp = L, r12 = x, r13 = y, rbx = n */
    /* Use r14 = i, r15 = row_ptr (L + i*n*8) */
    /* Initialize before loop */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* The above became messy. Let's write clean version from scratch. */
