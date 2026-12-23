    .section .text
    .globl trmv
    .type trmv, @function

trmv:
    /*
     * void trmv(long n, const double *L, const double *x, double *y)
     *
     * Registers (System V):
     *   rdi = n
     *   rsi = L
     *   rdx = x
     *   rcx = y
     */

    movq    r8, rdi          /* r8 = n */
    movq    r9, rsi          /* r9 = L base */
    movq    r10, rdx         /* r10 = x base */
    movq    r11, rcx         /* r11 = y base */

    /* row_stride = n * 8 */
    movq    r12, rdi
    shlq    $3, r12          /* r12 = 8*n */

    xorq    r13, r13         /* r13 = i = 0 */

.Loop_rows:
    cmpq    r13, r8
    jge     .Ldone

    /* row_ptr = L + i * row_stride */
    movq    rax, r13
    imulq   rax, r12         /* rax = i * 8 * n */
    leaq    (rax)(%r9), rbx  /* rbx = &L[i][0] */

    /* valid_count = i + 1 */
    movq    r14, r13
    incq    r14              /* r14 = i + 1 */

    /* vec_count = (i+1) & ~3 */
    movq    r15, r14
    andq    $-4, r15         /* r15 = vec_count */

    /* Vector part: sum L[i][j]*x[j] for j in [0, vec_count) in chunks of 4 */
    vzeroupper
    movq    rsi, rbx         /* rsi = &L[i][0] */
    movq    rdx, r10         /* rdx = x */
    movq    rax, r15
    shrq    $2, rax          /* rax = number of 4-element chunks */

    vzeroupper
.Lvec_loop:
    testq   rax, rax
    je      .Lvec_done
    vmulpd  ymm1, YMMWORD PTR [rsi], YMMWORD PTR [rdx]
    vaddpd  ymm0, ymm0, ymm1
    addq    $32, rsi
    addq    $32, rdx
    decq    rax
    jmp     .Lvec_loop

.Lvec_done:
    /* Horizontal reduce ymm0 -> xmm2 */
    movapd  xmm2, ymm0
    vextractf128 xmm1, ymm0, 1
    addsd   xmm2, xmm1
    shufpd  xmm1, xmm2, xmm2, 1
    addsd   xmm2, xmm1
    /* xmm2 low double = vector partial sum */

    /* y[i] = vector partial sum */
    movq    rax, r13
    shlq    $3, rax          /* rax = i * 8 */
    leaq    (rax)(%r11), rax /* rax = &y[i] */
    movsd   [rax], xmm2

    /* Remaining scalar elements: j from vec_count to i */
    subq    r15, r14         /* r14 = rem_count */
    testq   r14, r14
    jz      .Lrow_done

    /* rsi already points to &L[i][vec_count] after vector loop */
    /* rdx already points to &x[vec_count] after vector loop */
    movsd   xmm0, [rax]      /* load current y[i] */

.Lscalar_loop:
    testq   r14, r14
    jz      .Lstore_y
    movsd   xmm1, [rsi]
    mulsd   xmm1, [rdx]
    addsd   xmm0, xmm1
    addq    $8, rsi
    addq    $8, rdx
    decq    r14
    jmp     .Lscalar_loop

.Lstore_y:
    movsd   [rax], xmm0

.Lrow_done:
    incq    r13
    jmp     .Loop_rows

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
