    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* System V: rcx=m, rdx=n, xmm0=alpha, rsi=A, rdi=B */
    movsd   %xmm0, %xmm6       /* save alpha */

    movq    %rcx, %r14         /* r14 = m */
    movq    %rdx, %r15         /* r15 = n */
    movq    %rsi, %r12         /* r12 = A */
    movq    %rdi, %r13         /* r13 = B */

    /* compute strides */
    movq    %r14, %rax
    shlq    $3, %rax           /* 8*m */
    movq    %rax, %r11         /* r11 = 8m */
    movq    %r15, %rax
    shlq    $3, %rax           /* 8*n */
    movq    %rax, %r10         /* r10 = 8n */

    xorl    %ebx, %ebx         /* i = 0 */

.Louter:
    cmpq    %r14, %rbx
    jge     .Lend

    /* num_k = m - i - 1 */
    movq    %r14, %rax
    subq    %rbx, %rax
    decq    %rax               /* rax = m - i - 1 */
    movq    %rax, %r14         /* r14 = num_k (count) */

    /* B row i base */
    movq    %rbx, %rax
    imulq   %r10, %rax
    leaq    (%r13,%rax,1), %rax
    movq    %rax, %r8          /* r8 = &B[i][0] */

    /* If num_k == 0, just scale B[i][j] by alpha */
    testq   %r14, %r14
    je      .Lscale_only

    /* A[(i+1)][i] = A + (i+1)*8m + i*8 */
    movq    %rbx, %rax
    incq    %rax
    imulq   %r11, %rax
    movq    %rbx, %r9
    shlq    $3, %r9
    leaq    (%r12,%rax,1), %rax
    addq    %r9, %rax
    movq    %rax, %r9          /* r9 = A[(i+1)][i] */

    /* B[(i+1)][0] */
    movq    %rbx, %rax
    incq    %rax
    imulq   %r10, %rax
    leaq    (%r13,%rax,1), %rax
    movq    %rax, %r10         /* r10 = &B[i+1][0] (will step) */

.Lcol_loop:
    /* j from 0 to n-1 */
    xorl    %ecx, %ecx

.Linner_j:
    /* j in rcx */
    /* load B[i][j] as acc */
    leaq    (%r8,%rcx,8), %rax
    movsd   (%rax), %xmm1

    /* Set up pointers for k-loop: A[(i+1)][i] in r9, B[(i+1)][j] in rax */
    /* Recompute B[(i+1)][j] = B + (i+1)*8n + j*8 */
    movq    %rbx, %rax
    incq    %rax
    imulq   %r15, %rax         /* wait, we need 8n stride, not n */
    /* Actually: (i+1)*8n + j*8 */
    movq    %rbx, %rax
    incq    %rax
    imulq   %r10, %rax         /* (i+1)*8n */
    leaq    (%r13,%rax,1), %rax
    leaq    (%rax,%rcx,8), %rax
    /* rax = &B[i+1][j] */

    /* k-loop: r9 = A ptr, rax = B ptr, count = r14 */
    movq    %r9, %r11          /* r11 = A current */
    /* save r14 count in rax? No, rax is B ptr. Use a different approach. */
    /* Actually we can use the count in a separate way. Let's use r14 as count. */
    /* But r14 is already the count. Good. */
    /* Save B ptr in r10 temporarily? No, r10 is 8n. */
    /* Let's just use: r11 = A ptr, rax = B ptr, r14 = count */
    /* But we need to preserve r10 (8n) and r11 (8m) for stepping. */
    /* Problem: we're using r11 for A ptr but r11 holds 8m. */
    
    /* Let me use a cleaner register allocation:
       r8  = B row i base
       r9  = A base for current i (will be recomputed per i)
       r10 = 8n stride
       r11 = 8m stride
       r12 = A
       r13 = B
       r14 = k count
       r15 = n
       rbx = i
       rcx = j
       For k-loop, I'll use:
         rax = B[k][j] pointer
         r9  = A[k][i] pointer
         and I need to step r9 by 8m and rax by 8n
         I'll save 8m and 8n in r10 and r11 which are not clobbered in the k-loop
    */

    /* Recompute A[(i+1)][i] */
    movq    %rbx, %rax
    incq    %rax
    imulq   %r11, %rax         /* (i+1)*8m */
    movq    %rbx, %r9
    shlq    $3, %r9
    leaq    (%r12,%rax,1), %rax
    addq    %r9, %rax
    /* rax = A[(i+1)][i] */

.Lkloop:
    movsd   (%rax), %xmm2      /* A[k][i] */
    /* Need B[k][j] pointer. Let me use a different approach:
       I'll keep B pointer in a separate register. */
    /* This is getting messy. Let me restart with a cleaner structure. */

    /* I'll abort this approach and write a clean version. */
    jmp     .Lend              /* placeholder, will rewrite */

.Lscale_only:
    /* Scale B[i][0..n-1] by alpha */
    leaq    (%r8,%rcx,8), %rax
    movsd   (%rax), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   %xmm1, (%rax)
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .Lscale_only

    incq    %rbx
    jmp     .Louter

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
