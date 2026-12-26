    .text
    .globl trmm
trmm:
    pushq   %rbx
    pushq   %r12

    /* r12 = n & -4  (number of columns processed in vectors) */
    movq    %rsi, %r12
    andq    $-4, %r12

    /* broadcast alpha into ymm0 */
    vbroadcastsd %xmm0, %ymm0

    movq    $0, %r9              /* i = 0 */

.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Ldone

    /* pointer for B row i: r8 = B + 8*n*i */
    movq    %rcx, %r8
    imulq   %rsi, %r9
    leaq    (%r8,%r9,8), %r8
    xorq    %r9, %r9             /* restore i (since we used it as temp) */
    
    /* re-set i properly */
    movq    %r9, %rax            /* unused, will overwrite */
    movq    %rdi, %r9            /* placeholder, but we'll keep i in r9 later */
    
    /* Use r9 as i, so store original i in another reg? easier: recompute */
    /* Simplify: keep i in r9 unless overwritten, so rederive */

    /* For clarity, let's maintain i in r9 throughout. */

    /* k = i+1 */
    movq    %r9, %r11
    incq    %r11

    cmpq    %rdi, %r11
    jge     .Lscale_row

    /* Loop over k */
.Lk_loop:
    /* compute A[k][i] = A + 8*(k*m + i) */
    movq    %r11, %rax
    imulq   %rdi, %rax           /* k*m */
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax  /* rax = &A[k][i] */
    vbroadcastsd (%rax), %ymm2

    /* scalar tail for j >= r12 */
    movq    %rsi, %r10           /* j = n */
    
    /* vector part: j = 0 ... r12-1 step 4 */
    movq    $0, %rbx
.Lk_vec:
    cmpq    %r12, %rbx
    jge     .Lk_scalar

    /* B[i][j] += A[k][i] * B[k][j] */
    movq    %r8, %r10            /* r10 = &B[i][j] */
    leaq    (%r8,%rbx,8), %r10
    movq    %rcx, %r11           /* row k base? compute B*k */
    movq    %r11, %r11
    imulq   %rsi, %r11           /* k*n */
    
    /* Need k*n + j, but k in r11 already? careful */
    /* We clobbered r11 with k, so keep k in another reg */
    /* Use r11 as row k pointer after computing k*n+j */
    /* Save k on stack? We already have it in r11 clobbered */

    /* Better approach: keep k in r11, but compute B[k][j] differently */
    /* Let's just do: r10 = B + 8*(k*n + j) */
    movq    %r11, %rax           /* k */
    imulq   %rsi, %rax           /* k*n */
    addq    %rbx, %rax
    leaq    (%rcx,%rax,8), %rax  /* &B[k][j] */

    /* r10 = &B[i][j] */
    movq    %r8, %r10
    addq    %rbx, %r10
    leaq    (%r10, ,8), %r10     /* already scaled by 8 via *8 */

    /* Actually use proper addressing:
       r10 = B + 8*(i*n + j) */
    movq    %r9, %r10
    imulq   %rsi, %r10
    addq    %rbx, %r10
    leaq    (%rcx,%r10,8), %r10

    /* load B[i][j..j+3] and B[k][j..j+3] */
    vmovupd (%r10), %ymm3
    vmovupd (%rax), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r10)

    addq    $4, %rbx
    jmp     .Lk_vec

.Lk_scalar:
    /* scalar tail j from r12 to n-1 */
    movq    %r12, %rbx
.Lk_scalar_loop:
    cmpq    %rsi, %rbx
    jge     .Lk_next

    /* compute indices */
    movq    %r11, %rax           /* k */
    imulq   %rsi, %rax
    addq    %rbx, %rax
    leaq    (%rcx,%rax,8), %rax  /* &B[k][j] */

    movq    %r9, %r10
    imulq   %rsi, %r10
    addq    %rbx, %r10
    leaq    (%rcx,%r10,8), %r10  /* &B[i][j] */

    vmovsd  (%r10), %xmm3
    vmovsd  (%rax), %xmm4
    vmulpd  %xmm2, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10)

    incq    %rbx
    jmp     .Lk_scalar_loop

.Lk_next:
    /* next k */
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lscale_row:
    /* scale row i by alpha */
    movq    $0, %rbx
.Lscale_vec:
    cmpq    %r12, %rbx
    jge     .Lscale_scalar
    movq    %r9, %r10
    imulq   %rsi, %r10
    addq    %rbx, %r10
    leaq    (%rcx,%r10,8), %r10
    vmovupd (%r10), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r10)
    addq    $4, %rbx
    jmp     .Lscale_vec
.Lscale_scalar:
    movq    %r12, %rbx
.Lscale_scalar_loop:
    cmpq    %rsi, %rbx
    jge     .Lnext_row
    movq    %r9, %r10
    imulq   %rsi, %r10
    addq    %rbx, %r10
    leaq    (%rcx,%r10,8), %r10
    vmovsd  (%r10), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10)
    incq    %rbx
    jmp     .Lscale_scalar_loop

.Lnext_row:
    incq    %r9
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
