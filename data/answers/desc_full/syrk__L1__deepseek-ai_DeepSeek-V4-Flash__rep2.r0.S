/* syrk: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]  for j<=i */
    .text
    .globl syrk

/* Register mapping (System V):
   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
   rdx = C, rcx = A
   We'll use:
   r8  = row i
   r9  = col j
   r10 = inner k
   r11 = pointer to A[i] base
   r12 = pointer to A[j] base
   r13 = row stride for C (n elements = n*8 bytes)
   r14 = row stride for A (m elements = m*8 bytes)
   r15 = temporary
   rax = loop counters etc.
   xmm2 = alpha broadcast
   xmm3 = beta broadcast
   xmm4 = accumulator for sum
   xmm5 = tmp vector
   xmm6 = tmp vector for multiplication
*/

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          /* align stack */

    /* Broadcast alpha and beta to all lanes */
    vbroadcastsd %xmm0, %ymm2   /* alpha in all lanes */
    vbroadcastsd %xmm1, %ymm3   /* beta in all lanes */

    /* Compute strides */
    movq    %rdi, %r13          /* r13 = n */
    shlq    $3, %r13            /* r13 = n*8 (C row stride) */
    movq    %rsi, %r14          /* r14 = m */
    shlq    $3, %r14            /* r14 = m*8 (A row stride) */

    /* Outer loop: for i = 0..n-1 */
    xorl    %r8d, %r8d          /* i = 0 */
.Louter:
    cmpq    %rdi, %r8           /* i < n? */
    jge     .Lend

    /* Compute base pointers for row i: A[i] = A + i*m */
    movq    %rcx, %r11          /* r11 = A */
    movq    %r8, %rax           /* rax = i */
    imulq   %rsi, %rax          /* rax = i*m */
    shlq    $3, %rax            /* rax = i*m*8 */
    addq    %rax, %r11          /* r11 = &A[i][0] */

    /* Compute C[i] pointer: C + i*n */
    movq    %rdx, %r15          /* r15 = C */
    movq    %r8, %rax           /* rax = i */
    imulq   %rdi, %rax          /* rax = i*n */
    shlq    $3, %rax            /* rax = i*n*8 */
    addq    %rax, %r15          /* r15 = &C[i][0] */

    /* Inner loop: for j = 0..i */
    xorl    %r9d, %r9d          /* j = 0 */
.Linner:
    cmpq    %r8, %r9            /* j <= i? */
    jg      .Lnext_i

    /* Compute A[j] pointer: A + j*m */
    movq    %rcx, %r12          /* r12 = A */
    movq    %r9, %rax           /* rax = j */
    imulq   %rsi, %rax          /* rax = j*m */
    shlq    $3, %rax            /* rax = j*m*8 */
    addq    %rax, %r12          /* r12 = &A[j][0] */

    /* Accumulate sum over k = 0..m-1 */
    vxorpd  %ymm4, %ymm4, %ymm4 /* sum = 0 */

    movq    %rsi, %r10          /* k = 0 */
    movq    %r11, %rax          /* pA = &A[i][0] */
    movq    %r12, %rbx          /* pB = &A[j][0] */

    /* Vector loop: process 4 doubles at a time */
    cmpq    $4, %r10
    jl      .Lscalar_remainder

    /* Align to 32-byte? Not necessary for correctness, just do chunks of 4 */
.Lvector_loop:
    cmpq    $3, %r10            /* while m-k >= 4 */
    jle     .Lscalar_remainder

    vmovupd (%rax), %ymm5       /* load 4 doubles from A[i] */
    vmovupd (%rbx), %ymm6       /* load 4 doubles from A[j] */
    vmulpd  %ymm6, %ymm5, %ymm5 /* multiply element-wise */
    vaddpd  %ymm5, %ymm4, %ymm4 /* accumulate */

    addq    $32, %rax
    addq    $32, %rbx
    subq    $4, %r10
    jmp     .Lvector_loop

.Lscalar_remainder:
    /* process remaining 0..3 elements */
    testq   %r10, %r10
    jz      .Lsum_done

.Lscalar_loop:
    movsd   (%rax), %xmm5
    mulsd   (%rbx), %xmm5
    addsd   %xmm5, %xmm4        /* accumulate in low double of ymm4 */
    addq    $8, %rax
    addq    $8, %rbx
    decq    %r10
    jnz     .Lscalar_loop

.Lsum_done:
    /* Horizontal sum of ymm4: sum all 4 lanes */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovsd  %xmm4, %xmm5        /* xmm5 = sum in low double */

    /* Now compute: C[i][j] = beta * C[i][j] + alpha * sum */
    /* Load C[i][j] */
    movq    %r15, %rax
    movq    %r9, %rbx
    shlq    $3, %rbx
    addq    %rbx, %rax          /* &C[i][j] */
    movsd   (%rax), %xmm4       /* old value */

    /* beta * old */
    vmulsd  %xmm3, %xmm4, %xmm4 /* note: xmm3 has beta broadcast, low is beta */

    /* alpha * sum */
    vmulsd  %xmm2, %xmm5, %xmm5

    /* add */
    vaddsd  %xmm5, %xmm4, %xmm4

    /* store */
    movsd   %xmm4, (%rax)

    /* next j */
    incq    %r9
    jmp     .Linner

.Lnext_i:
    /* next i */
    incq    %r8
    jmp     .Louter

.Lend:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
