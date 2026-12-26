.section .text
.globl syrk
.type syrk, @function
syrk:
    /* System V ABI:
       rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
       rbx, r12-r15 are callee-saved. We only use rbx. */

    push    rbx                     /* save callee-saved rbx */

    /* rbx = m rounded down to a multiple of 4 (vector loop limit) */
    mov     rbx, rsi
    and     rbx, -4                 /* rbx = m & -4 */

    /* r9 = pointer to current row of C (starts at C) */
    mov     r9, rdx

    /* r8 = pointer to current row i of A (starts at A) */
    mov     r8, rcx

    /* rdx = row index i = 0 */
    xor     rdx, rdx

    /* Outer loop over i = 0 .. n-1 */
.Louter:
    cmp     rdx, rdi                /* compare i with n */
    jge     .Lend_outer             /* if i >= n, exit */

    /* Inner loop over j = 0 .. i */
    mov     r10, rcx                /* r10 = pointer to row j of A (starts at A) */
    xor     r11, r11                /* r11 = j = 0 */

.Linner:
    cmp     r11, rdx                /* compare j with i */
    jg      .Lnext_i                /* if j > i, go to next i */

    /* Compute dot product of row i (r8) and row j (r10) */
    vxorpd  ymm2, ymm2, ymm2        /* zero vector accumulator */

    /* Vectorized part: k = 0 .. rbx-1 step 4 */
    xor     rax, rax                /* rax = k */
    test    rbx, rbx
    jz      .Lscalar_loop           /* skip vector loop if m < 4 */

.Lvec_loop:
    vmovupd ymm3, [r8 + rax*8]      /* load 4 elements from row i */
    vmulpd  ymm3, ymm3, [r10 + rax*8]  /* multiply by 4 elements from row j */
    vaddpd  ymm2, ymm2, ymm3        /* accumulate */
    add     rax, 4
    cmp     rax, rbx
    jl      .Lvec_loop

    /* Reduction of ymm2 to a scalar in xmm2, then scalar tail */
.Lscalar_loop:
    vextractf128 xmm3, ymm2, 1      /* extract high 128 bits */
    vaddpd  xmm2, xmm2, xmm3        /* add low and high 128 bits */
    vhaddpd xmm2, xmm2, xmm2        /* horizontal add: xmm2[63:0] = sum of 4 lanes */

    /* Scalar tail: k = rbx .. m-1 */
    cmp     rax, rsi
    jge     .Ldot_done
.Lscalar_tail:
    movsd   xmm3, [r8 + rax*8]      /* load A[i][k] */
    mulsd   xmm3, [r10 + rax*8]     /* multiply by A[j][k] */
    addsd   xmm2, xmm3              /* accumulate */
    inc     rax
    cmp     rax, rsi
    jl      .Lscalar_tail

.Ldot_done:
    /* xmm2 now holds the dot product */
    mulsd   xmm2, xmm0              /* multiply by alpha */

    /* Load C[i][j], multiply by beta, add alpha*dot, store back */
    movsd   xmm3, [r9 + r11*8]      /* load C[i][j] */
    mulsd   xmm3, xmm1              /* multiply by beta */
    addsd   xmm3, xmm2              /* add alpha*dot */
    movsd   [r9 + r11*8], xmm3      /* store C[i][j] */

    /* Advance to next j */
    lea     r10, [r10 + rsi*8]      /* r10 += m*8 (next row of A) */
    inc     r11
    jmp     .Linner

.Lnext_i:
    /* Advance to next row i */
    lea     r9, [r9 + rdi*8]        /* r9 += n*8 (next row of C) */
    lea     r8, [r8 + rsi*8]        /* r8 += m*8 (next row of A) */
    inc     rdx
    jmp     .Louter

.Lend_outer:
    pop     rbx
    vzeroupper
    ret

.size syrk, .-syrk
