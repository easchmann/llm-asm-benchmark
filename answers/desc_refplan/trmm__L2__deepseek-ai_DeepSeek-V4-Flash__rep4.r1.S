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

    /* vector part: j = 0 ... r12-1 step 4 */
    movq    $0, %rbx
.Lk_vec:
    cmpq    %r12, %rbx
    jge     .Lk_scalar

    /* compute pointers:
       r10 = &B[i][j]
       rax = &B[k][j] */
    movq    %r9, %r10
    imulq   %rsi, %r10
    addq    %rbx, %r10
    shlq    $3, %r10
    addq    %rcx, %r10           /* r10 = B + 8*(i*n + j) */

    movq    %r11, %rax
    imulq   %rsi, %rax
    addq    %rbx, %rax
    shlq    $3, %rax
    addq    %rcx, %rax           /* rax = B + 8*(k*n + j) */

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
    movq    %r9, %r10
    imulq   %rsi, %r10
    addq    %rbx, %r10
    shlq    $3, %r10
    addq    %rcx, %r10           /* r10 = &B[i][j] */

    movq    %r11, %rax
    imulq   %rsi, %rax
    addq    %rbx, %rax
    shlq    $3, %rax
    addq    %rcx, %rax           /* rax = &B[k][j] */

    vmovsd  (%r10), %xmm3
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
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
    shlq    $3, %r10
    addq    %rcx, %r10           /* r10 = &B[i][j] */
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
    shlq    $3, %r10
    addq    %rcx, %r10           /* r10 = &B[i][j] */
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
