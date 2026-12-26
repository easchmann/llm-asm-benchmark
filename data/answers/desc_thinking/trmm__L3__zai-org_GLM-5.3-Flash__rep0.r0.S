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
 *      rdi  m          rsi  n          rdx  A           rcx  B
 *      r8   n*8 (row byte stride of B)
 *      r10  i          r12  k          rbx  &B[i][0]
 *      r11  j counter  r14  walk ptr (row i)   r13  walk ptr (row k)
 *      ymm15 alpha     ymm14 alpha*A[k][i]     ymm0/ymm1 scratch
 */

    .text
    .globl  trmm
    .p2align 5
trmm:
    push    rbx
    push    r12
    push    r13
    push    r14

    vbroadcastsd    ymm15, xmm0         /* ymm15 = alpha in every lane     */
    mov     r8, rsi
    shl     r8, 3                       /* r8 = n * 8                      */
    lea     r10, [rdi - 1]              /* i = m - 1                       */

.Li_loop:
    /* rbx = &B[i][0] */
    mov     rax, r10
    imul    rax, r8
    lea     rbx, [rcx + rax]

    /* ---------- pass 1: row i of B *= alpha ---------- */
    mov     r11, rsi
    lea     r14, [rbx]
.Lscale_vec:
    cmp     r11, 4
    jl      .Lscale_2
    vmulpd  ymm0, ymm15, [r14]
    vmovupd [r14], ymm0
    add     r14, 32
    sub     r11, 4
    jmp     .Lscale_vec
.Lscale_2:
    cmp     r11, 2
    jl      .Lscale_1
    vmulpd  xmm0, xmm15, [r14]
    vmovupd [r14], xmm0
    add     r14, 16
    sub     r11, 2
.Lscale_1:
    test    r11, r11
    jz      .Lstart_k
    vmulsd  xmm0, xmm15, [r14]
    vmovsd  [r14], xmm0

    /* ---------- pass 2: B[i][:] += alpha*A[k][i] * B[k][:] ---------- */
.Lstart_k:
    lea     r12, [r10 + 1]              /* k = i + 1                       */
    cmp     r12, rdi
    jge     .Lnext_i
.Lk_loop:
    /* scalar A[k][i] = A[k*m + i] */
    mov     rax, r12
    imul    rax, rdi                    /* k * m                           */
    add     rax, r10                    /* k * m + i                       */
    vmulsd  xmm1, xmm15, [rdx + rax*8]  /* alpha * A[k][i]                 */
    vbroadcastsd    ymm14, xmm1         /* broadcast over the vector       */

    /* r13 = &B[k][0] */
    mov     rax, r12
    imul    rax, r8
    lea     r13, [rcx + rax]

    mov     r11, rsi
    lea     r14, [rbx]
.Lacc_vec:
    cmp     r11, 4
    jl      .Lacc_2
    vmovupd ymm0, [r14]
    vmulpd  ymm1, ymm14, [r13]
    vaddpd  ymm0, ymm0, ymm1
    vmovupd [r14], ymm0
    add     r14, 32
    add     r13, 32
    sub     r11, 4
    jmp     .Lacc_vec
.Lacc_2:
    cmp     r11, 2
    jl      .Lacc_1
    vmovupd xmm0, [r14]
    vmulpd  xmm1, xmm14, [r13]
    vaddpd  xmm0, xmm0, xmm1
    vmovupd [r14], xmm0
    add     r14, 16
    add     r13, 16
    sub     r11, 2
.Lacc_1:
    test    r11, r11
    jz      .Lk_next
    vmovsd  xmm0, [r14]
    vmulsd  xmm1, xmm14, [r13]
    vaddsd  xmm0, xmm0, xmm1
    vmovsd  [r14], xmm0
.Lk_next:
    inc     r12
    cmp     r12, rdi
    jl      .Lk_loop

.Lnext_i:
    dec     r10                         /* i-- , continue while i >= 0     */
    jns     .Li_loop

    vzeroupper
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
