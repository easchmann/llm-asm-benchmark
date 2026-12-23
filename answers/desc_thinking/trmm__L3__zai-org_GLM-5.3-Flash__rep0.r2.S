/*  trmm:  B := alpha * A^T * B
 *
 *  A is m x m unit lower triangular (row-major, only k > i entries used),
 *  B is m x n row-major, overwritten in place.
 *
 *  Result:  B[i][j] = alpha * ( Borig[i][j] + sum_{k=i+1..m-1} A[k][i]*Borig[k][j] )
 *
 *  We sweep i ascending from 0 to m-1.  Row i's update only READS rows
 *  k > i (still untouched original data) and WRITES row i; once row i is
 *  written (accumulation + alpha scaling) it is never read again, so the
 *  in-place update computes the true product with the ORIGINAL B.
 *  The inner work is vectorized over the row index j with AVX (rows of B
 *  are contiguous in j).  Alpha is applied when finishing each row.
 *
 *  Register usage:
 *      %rdi  m          %rsi  n          %rdx  A           %rcx  B
 *      %r8   n*8 (row byte stride of B)
 *      %r10  i          %r12  k          %rbx  &B[i][0]
 *      %r11  j counter  %r14  walk ptr (row i)   %r13  walk ptr (row k)
 *      %ymm15 alpha     %ymm14 A[k][i] broadcast    %ymm0/%ymm1 scratch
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
    xorl    %eax, %eax
    movq    %rax, %r10                  /* i = 0                         */
    movq    %rsi, %r8
    shlq    $3, %r8                     /* r8 = n * 8                    */

.Li_loop:
    /* rbx = &B[i][0] */
    movq    %r10, %rax
    imulq   %r8, %rax
    leaq    (%rcx,%rax), %rbx

    /* ---------- pass 1: B[i][:] += A[k][i] * B[k][:]  for k > i ---------- */
    leaq    1(%r10), %r12               /* k = i + 1                     */
    cmpq    %rdi, %r12
    jge     .Lscale_row
.Lk_loop:
    /* scalar A[k][i] = A[k*m + i] */
    movq    %r12, %rax
    imulq   %rdi, %rax                  /* k * m                         */
    addq    %r10, %rax                  /* k * m + i                     */
    vmovsd  (%rdx,%rax,8), %xmm1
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

    /* ---------- pass 2: row i of B *= alpha ---------- */
.Lscale_row:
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
    jz      .Lnext_i
    vmulsd  (%r14), %xmm15, %xmm0
    vmovsd  %xmm0, (%r14)

.Lnext_i:
    incq    %r10                        /* i++ while i < m               */
    cmpq    %rdi, %r10
    jl      .Li_loop

    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
