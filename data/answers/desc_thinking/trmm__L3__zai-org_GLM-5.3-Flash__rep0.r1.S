/*  trmm:  B := alpha * A^T * B
 *
 *  A is m x m unit lower triangular (row-major, only k > i entries used),
 *  B is m x n row-major, overwritten in place.
 *
 *  Result:  B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i]*B[k][j] )
 *
 *  We sweep i from m-1 down to 0.  When we reach row i, rows i+1..m-1 of B
 *  already hold their final values, so they can be read safely while row i
 *  is updated in place.  The inner work is vectorized over the row index j
 *  with 256-bit AVX loads/stores (rows of B are contiguous in j).
 *
 *  Register usage:
 *      %rdi  m          %rsi  n          %rdx  A           %rcx  B
 *      %r8   n*8 (row byte stride of B)
 *      %r10  i          %r12  k          %rbx  &B[i][0]
 *      %r11  j counter  %r14  walk ptr (row i)   %r13  walk ptr (row k)
 *      %ymm15 alpha     %ymm14 alpha*A[k][i]     %ymm0/%ymm1 scratch
 */

    .text
    .globl  trmm
    .p2align 5
trmm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    vbroadcastsd %xmm0, %ymm15          /* ymm15 = alpha in every lane   */
    movq    %rsi, %r8
    shlq    $3, %r8                     /* r8 = n * 8                    */
    leaq    -1(%rdi), %r10              /* i = m - 1                     */

.Li_loop:
    /* rbx = &B[i][0] */
    movq    %r10, %rax
    imulq   %r8, %rax
    leaq    (%rcx,%rax), %rbx

    /* ---------- pass 1: row i of B *= alpha ---------- */
    movq    %rsi, %r11
    movq    %rbx, %r14
.Lscale_vec:
    cmpq    $4, %r11
    jl      .Lscale_2
    vmulpd  (%r14), %ymm15, %ymm0
    vmovupd %ymm0, (%r14)
    addq    $32, %r14
    subq    $4, %r11
    jmp     .Lscale_vec
.Lscale_2:
    cmpq    $2, %r11
    jl      .Lscale_1
    vmulpd  (%r14), %xmm15, %xmm0
    vmovupd %xmm0, (%r14)
    addq    $16, %r14
    subq    $2, %r11
.Lscale_1:
    testq   %r11, %r11
    jz      .Lstart_k
    vmulsd  (%r14), %xmm15, %xmm0
    vmovsd  %xmm0, (%r14)

    /* ---------- pass 2: B[i][:] += alpha*A[k][i] * B[k][:] ---------- */
.Lstart_k:
    leaq    1(%r10), %r12               /* k = i + 1                     */
    cmpq    %rdi, %r12
    jge     .Lnext_i
.Lk_loop:
    /* scalar A[k][i] = A[k*m + i] */
    movq    %r12, %rax
    imulq   %rdi, %rax                  /* k * m                         */
    addq    %r10, %rax                  /* k * m + i                     */
    vmulsd  (%rdx,%rax,8), %xmm15, %xmm1
    vbroadcastsd %xmm1, %ymm14

    /* r13 = &B[k][0] */
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%rcx,%rax), %r13

    movq    %rsi, %r11
    movq    %rbx, %r14
.Lacc_vec:
    cmpq    $4, %r11
    jl      .Lacc_2
    vmovupd (%r14), %ymm0
    vmulpd  (%r13), %ymm14, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r14)
    addq    $32, %r14
    addq    $32, %r13
    subq    $4, %r11
    jmp     .Lacc_vec
.Lacc_2:
    cmpq    $2, %r11
    jl      .Lacc_1
    vmovupd (%r14), %xmm0
    vmulpd  (%r13), %xmm14, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%r14)
    addq    $16, %r14
    addq    $16, %r13
    subq    $2, %r11
.Lacc_1:
    testq   %r11, %r11
    jz      .Lk_next
    vmovsd  (%r14), %xmm0
    vmulsd  (%r13), %xmm14, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14)
.Lk_next:
    incq    %r12
    cmpq    %rdi, %r12
    jl      .Lk_loop

.Lnext_i:
    decq    %r10                        /* i--, continue while i >= 0    */
    jns     .Li_loop

    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
