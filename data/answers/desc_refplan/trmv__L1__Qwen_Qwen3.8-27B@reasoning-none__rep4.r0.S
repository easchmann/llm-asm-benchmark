    .section .text
    .globl trmv
    .type trmv, @function

trmv:
    /* 
     * void trmv(long n, const double *L, const double *x, double *y)
     * 
     * Registers:
     *   rdi = n
     *   rsi = L
     *   rdx = x  
     *   rcx = y
     */
    mov     r8, rdi          /* r8 = n */
    mov     r9, rsi          /* r9 = L base */
    mov     r10, rdx         /* r10 = x base */
    mov     r11, rcx         /* r11 = y base */
    mov     r14, rdi         /* r14 = n */
    shl     r14, 3           /* r14 = 8*n (row stride) */
    xor     r13, r13         /* r13 = i = 0 */

.Loop_rows:
    cmp     r13, r8
    jge     .Ldone

    /* Compute row pointer: L + i * 8 * n */
    mov     rax, r13
    mul     r14              /* rax = i * 8 * n */
    lea     rbx, [r9 + rax]  /* rbx = &L[i][0] */

    /* valid_count = i + 1 */
    mov     r15, r13
    inc     r15              /* r15 = i + 1 */

    /* vec_count = (i+1) & ~3 */
    mov     rcx, r15
    and     rcx, -4          /* rcx = vec_count */

    /* Vector part */
    xorps   ymm0, ymm0
    mov     rsi, rbx         /* rsi = &L[i][0] */
    mov     rdx, r10         /* rdx = x */
    mov     rax, rcx
    shr     rax, 2           /* rax = vec_count / 4 = number of chunks */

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
    /* Reduce ymm0 to scalar */
    movapd  xmm2, ymm0
    vextractf128 xmm1, ymm0, 1
    addsd   xmm2, xmm1
    shufpd  xmm1, xmm2, xmm2, 1
    addsd   xmm2, xmm1
    /* xmm2[0] is the vector sum */

    /* Store initial y[i] = vector sum */
    mov     rax, r13
    shl     rax, 3           /* rax = i * 8 */
    lea     rax, [r11 + rax] /* rax = &y[i] */
    movsd   [rax], xmm2

    /* Remaining scalar elements */
    sub     r15, rcx         /* r15 = rem_count = (i+1) - vec_count */
    test    r15, r15
    jz      .Lrow_done

    /* rsi = &L[i][vec_count], rdx = &x[vec_count] */
    movsd   xmm0, [rax]      /* load current y[i] */

.Lscalar_loop:
    test    r15, r15
    jz      .Lstore_y
    mulsd   xmm1, [rsi]
    mulsd   xmm1, [rdx]
    addsd   xmm0, xmm1
    add     rsi, 8
    add     rdx, 8
    dec     r15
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
