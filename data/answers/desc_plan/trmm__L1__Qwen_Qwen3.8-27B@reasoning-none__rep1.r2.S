    .text
    .globl trmm
    .type trmm, @function

trmm:
    /* Arguments (System V x86-64):
       %rdi = B
       %rsi = A
       %rdx = n
       %rcx = m
       %xmm0 = alpha
    */

    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rax
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %r8
    subq    $16, %rsp          /* align to 32 bytes (was 16, now 32) */

    /* Save XMM callee-saved registers (xmm6-xmm15) */
    movsd   %xmm0, -32(%rsp)   /* store alpha temporarily, will reload */
    
    /* Save xmm6-xmm15 (8 xmm registers = 32 bytes each in YMM form, but we only need xmm part) */
    movdqu  %xmm6, -48(%rsp)
    movdqu  %xmm7, -64(%rsp)
    movdqu  %xmm8, -80(%rsp)
    movdqu  %xmm9, -96(%rsp)
    movdqu  %xmm10, -112(%rsp)
    movdqu  %xmm11, -128(%rsp)
    movdqu  %xmm12, -144(%rsp)
    movdqu  %xmm13, -160(%rsp)
    movdqu  %xmm14, -176(%rsp)
    movdqu  %xmm15, -192(%rsp)

    /* Load alpha into a working register */
    movsd   -32(%rsp), %xmm6

    /* Set up key values */
    movq    %rcx, %r12         /* r12 = m */
    movq    %rdx, %r13         /* r13 = n */
    movq    %rsi, %r14         /* r14 = A pointer */
    movq    %rdi, %r15         /* r15 = B pointer */

    /* Compute strides: 8*m and 8*n */
    movq    %r12, %rax
    shlq    $3, %rax           /* 8*m */
    movq    %rax, %r10         /* r10 = stride_A = 8*m */
    movq    %r13, %rax
    shlq    $3, %rax           /* 8*n */
    movq    %rax, %r11         /* r11 = stride_B = 8*n */

    /* r8 = outer loop counter i, from 0 to m-1 */
    xorl    %r8d, %r8d

.Louter:
    cmpq    %r12, %r8
    jge     .Ldone_outer

    /* r8 = i */
    /* num_k = m - i - 1 */
    movq    %r12, %rax
    subq    %r8, %rax
    decq    %rax               /* rax = m - i - 1 */
    movq    %rax, %r9          /* r9 = num_k */

    /* Compute B row i base: B + i * 8*n */
    movq    %r8, %rax
    imulq   %r11, %rax
    leaq    (%r15,%rax), %rax
    movq    %rax, %rcx         /* rcx = &B[i][0] */

    /* If num_k == 0, just scale B[i][j] by alpha for all j */
    testq   %r9, %r9
    je      .Lscale_only

    /* Otherwise, for each column j, compute:
         B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]) */

    /* Precompute A base for column i: A + (i+1)*8*m + i*8 */
    movq    %r8, %rax
    incq    %rax               /* rax = i+1 */
    imulq   %r10, %rax         /* (i+1)*8*m */
    movq    %r8, %rbx
    shlq    $3, %rbx           /* i*8 */
    leaq    (%r14,%rax), %rax
    addq    %rbx, %rax         /* rax = A[(i+1)][i] */
    movq    %rax, %rdx         /* rdx = A_col_base (starting at k=i+1) */

    /* Precompute B base for row i+1: B + (i+1)*8*n */
    movq    %r8, %rax
    incq    %rax               /* i+1 */
    imulq   %r11, %rax
    leaq    (%r15,%rax), %rax
    movq    %rax, %r9          /* r9 = &B[i+1][0] */

    /* Now loop over columns j = 0 to n-1 */
    xorl    %ebx, %ebx         /* ebx = j */

.Lcol_loop:
    cmpq    %r13, %rbx
    jge     .Lnext_i

    /* For column j (in rbx):
       Load B[i][j] into accumulator
       Then accumulate sum over k from i+1 to m-1 of A[k][i] * B[k][j]
       Finally: B[i][j] = alpha * (B[i][j] + sum)
    */

    /* Load B[i][j] */
    leaq    (%rcx,%rbx,8), %rax
    movsd   (%rax), %xmm0      /* xmm0 = B[i][j] */

    /* Initialize sum to 0 */
    xorpd   %xmm1, %xmm1       /* xmm1 = 0.0 */

    /* Set up k-loop:
       A_ptr starts at A[(i+1)][i] = rdx
       B_ptr starts at B[(i+1)][j] = r9 + j*8
       Count = num_k = m - i - 1 (stored in... we need to recompute or save)
    */

    /* We need num_k again. Recompute: m - i - 1 */
    movq    %r12, %rax
    subq    %r8, %rax
    decq    %rax               /* rax = num_k */

    /* Set up pointers */
    movq    %rdx, %r10         /* r10 = A current (A[k][i]) */
    leaq    (%r9,%rbx,8), %r11 /* r11 = B current (B[k][j]) */

    /* k-loop: rax = remaining count */
    testq   %rax, %rax
    jle     .Lafter_kloop

.Lkloop:
    /* Load A[k][i] and B[k][j] */
    movsd   (%r10), %xmm2      /* A[k][i] */
    movsd   (%r11), %xmm3      /* B[k][j] */

    /* Accumulate: sum += A[k][i] * B[k][j] */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    /* Step pointers */
    addq    %r10, %r10
    addq    %r11, %r11

    decq    %rax
    jg      .Lkloop

.Lafter_kloop:
    /* B[i][j] = alpha * (B[i][j] + sum) */
    addsd   %xmm1, %xmm0       /* xmm0 = B[i][j] + sum */
    mulsd   %xmm6, %xmm0       /* xmm0 = alpha * (B[i][j] + sum) */
    movsd   %xmm0, (%rcx,%rbx,8)

    /* Next column */
    incq    %rbx
    jmp     .Lcol_loop

.Lscale_only:
    /* num_k == 0: just B[i][j] = alpha * B[i][j] for all j */
    xorl    %ebx, %ebx

.Lscale_loop:
    cmpq    %r13, %rbx
    jge     .Lnext_i
    leaq    (%rcx,%rbx,8), %rax
    movsd   (%rax), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, (%rax)
    incq    %rbx
    jmp     .Lscale_loop

.Lnext_i:
    incq    %r8
    jmp     .Louter

.Ldone_outer:
    /* Epilogue: restore callee-saved registers */
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    /* Restore XMM callee-saved registers */
    movdqu  -192(%rsp), %xmm15
    movdqu  -176(%rsp), %xmm14
    movdqu  -160(%rsp), %xmm13
    movdqu  -144(%rsp), %xmm12
    movdqu  -128(%rsp), %xmm11
    movdqu  -112(%rsp), %xmm10
    movdqu  -96(%rsp), %xmm9
    movdqu  -80(%rsp), %xmm8
    movdqu  -64(%rsp), %xmm7
    movdqu  -48(%rsp), %xmm6

    addq    $16, %rsp
    ret

    .size trmm, .-trmm
