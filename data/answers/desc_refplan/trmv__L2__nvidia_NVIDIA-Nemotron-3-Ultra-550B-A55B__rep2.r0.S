.section .text
.align 16
.globl trmv
.type trmv, @function

trmv:
    /* Arguments:
       rdi = n
       rsi = L (base pointer)
       rdx = x
       rcx = y
    */

    /* Compute row stride in bytes: n * 8 */
    lea    r10, [rdi*8]        /* r10 = row_stride */

    /* Initialize row pointer to L */
    mov    r11, rsi            /* r11 = current_row_ptr */

    /* Row index i = 0 */
    xor    r8, r8              /* r8 = i */

.outer_loop:
    cmp    r8, rdi             /* compare i with n */
    jge    .done               /* if i >= n, exit */

    /* vector_limit = (i + 1) & -4 (largest multiple of 4 <= i+1) */
    lea    rax, [r8 + 1]       /* rax = i + 1 */
    and    rax, -4             /* rax = vector_limit */

    /* Clear accumulator ymm0 */
    vxorpd ymm0, ymm0, ymm0

    /* Column index j = 0 */
    xor    r9, r9              /* r9 = j */

.inner_vec_loop:
    cmp    r9, rax
    jge    .reduce_vector      /* if j >= vector_limit, go to reduction */

    /* Load 4 doubles from L row: current_row_ptr + 8*j */
    vmovupd ymm1, [r11 + r9*8]

    /* Load 4 doubles from x: x + 8*j */
    vmovupd ymm2, [rdx + r9*8]

    /* Multiply and accumulate */
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1

    add    r9, 4               /* j += 4 */
    jmp    .inner_vec_loop

.reduce_vector:
    /* Horizontal reduction of ymm0 (4 partial sums) to scalar in xmm0 */
    vextractf128 xmm1, ymm0, 1     /* xmm1 = high 128 bits (lanes 2,3) */
    vaddpd       xmm0, xmm0, xmm1  /* xmm0 = low128 + high128 = [p0+p2, p1+p3] */
    vhaddpd      xmm0, xmm0, xmm0  /* xmm0 = [p0+p1+p2+p3, p0+p1+p2+p3] */

    /* Now xmm0[63:0] holds the sum of the vectorized part.
       Process remaining columns j from vector_limit to i (inclusive) */
.tail_loop:
    cmp    r9, r8
    jg     .store_result   /* if j > i, done with this row */

    /* Load L[i][j] and x[j] */
    vmovsd xmm1, [r11 + r9*8]   /* L[i][j] */
    vmovsd xmm2, [rdx + r9*8]   /* x[j] */

    /* Multiply and accumulate */
    vmulsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1

    inc    r9
    jmp    .tail_loop

.store_result:
    /* Store result to y[i] */
    vmovsd [rcx + r8*8], xmm0

    /* Advance to next row */
    add    r11, r10        /* current_row_ptr += row_stride */
    inc    r8              /* i++ */
    jmp    .outer_loop

.done:
    vzeroupper
    ret

.size trmv, .-trmv
