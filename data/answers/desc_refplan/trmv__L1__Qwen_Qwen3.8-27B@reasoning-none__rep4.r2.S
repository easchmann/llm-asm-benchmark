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

    mov     r8, rdi          /* r8 = n */
    mov     r9, rsi          /* r9 = L base */
    mov     r10, rdx         /* r10 = x base */
    mov     r11, rcx         /* r11 = y base */

    /* row_stride = n * 8 */
    mov     r12, rdi
    shl     r12, 3           /* r12 = 8*n */

    xor     r13, r13         /* r13 = i = 0 */

.Loop_rows:
    cmp     r13q, r8
    jge     .Ldone

    /* row_ptr = L + i * row_stride */
    mov     rax, r13
    imul    rax, r12         /* rax = i * 8 * n */
    lea     rbx, [r9 + rax]  /* rbx = &L[i][0] */

    /* valid_count = i + 1 */
    mov     r14, r13
    inc     r14              /* r14 = i + 1 */

    /* vec_count = (i+1) & ~3 */
    mov     r15, r14
    and     r15, -4          /* r15 = vec_count */

    /* Vector part: sum L[i][j]*x[j] for j in [0, vec_count) in chunks of 4 */
    vzeroall ymm0
    mov     rsi, rbx         /* rsi = &L[i][0] */
    mov     rdx, r10         /* rdx = x */
    mov     rax, r15
    shr     rax, 2           /* rax = number of 4-element chunks */

.Lvec_loop:
    test    rax, rax
    je      .Lvec_done
    vmulpd  ymm1, YMMWORD PTR [rsi], YMMWORD PTR [rdx]
    vaddpd  ymm0, ymm0, ymm1
    add     rsi, 32
    add     rdx, 32
    dec     rax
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
    mov     rax, r13
    shl     rax, 3           /* rax = i * 8 */
    lea     rax, [r11 + rax] /* rax = &y[i] */
    movsd   [rax], xmm2

    /* Remaining scalar elements: j from vec_count to i */
    sub     r14, r15         /* r14 = rem_count */
    test    r14, r14
    jz      .Lrow_done

    /* rsi already points to &L[i][vec_count] after vector loop */
    /* rdx already points to &x[vec_count] after vector loop */
    movsd   xmm0, [rax]      /* load current y[i] */

.Lscalar_loop:
    test    r14, r14
    jz      .Lstore_y
    mulsd   xmm1, [rsi]
    mulsd   xmm1, [rdx]
    addsd   xmm0, xmm1
    add     rsi, 8
    add     rdx, 8
    dec     r14
    jmp     .Lscalar_loop

.Lstore_y:
    movsd   [rax], xmm0

.Lrow_done:
    inc     r13
    jmp     .Loop_rows

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
