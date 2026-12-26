.section .text
.globl syrk
.type syrk, @function
syrk:
    /* System V ABI:
       rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
       rbx, r12-r15 are callee-saved. We only use rbx. */

    push    %rbx                     /* save callee-saved rbx */

    /* rbx = m rounded down to a multiple of 4 (vector loop limit) */
    mov     %rsi, %rbx
    and     $-4, %rbx                /* rbx = m & -4 */

    /* r9 = pointer to current row of C (starts at C) */
    mov     %rdx, %r9

    /* r8 = pointer to current row i of A (starts at A) */
    mov     %rcx, %r8

    /* rdx = row index i = 0 */
    xor     %rdx, %rdx

    /* Outer loop over i = 0 .. n-1 */
.Louter:
    cmp     %rdi, %rdx               /* compare i with n */
    jge     .Lend_outer              /* if i >= n, exit */

    /* Inner loop over j = 0 .. i */
    mov     %rcx, %r10               /* r10 = pointer to row j of A (starts at A) */
    xor     %r11, %r11               /* r11 = j = 0 */

.Linner:
    cmp     %rdx, %r11               /* compare j with i */
    jg      .Lnext_i                 /* if j > i, go to next i */

    /* Compute dot product of row i (r8) and row j (r10) */
    vxorpd  %ymm2, %ymm2, %ymm2      /* zero vector accumulator */

    /* Vectorized part: k = 0 .. rbx-1 step 4 */
    xor     %rax, %rax               /* rax = k */
    test    %rbx, %rbx
    jz      .Lscalar_loop            /* skip vector loop if m < 4 */

.Lvec_loop:
    vmovupd (%r8, %rax, 8), %ymm3    /* load 4 elements from row i */
    vmulpd  (%r10, %rax, 8), %ymm3, %ymm3  /* multiply by 4 elements from row j */
    vaddpd  %ymm3, %ymm2, %ymm2      /* accumulate */
    add     $4, %rax
    cmp     %rbx, %rax
    jl      .Lvec_loop

    /* Reduction of ymm2 to a scalar in xmm2, then scalar tail */
.Lscalar_loop:
    vextractf128 $1, %ymm2, %xmm3    /* extract high 128 bits */
    vaddpd  %xmm3, %xmm2, %xmm2      /* add low and high 128 bits */
    vhaddpd %xmm2, %xmm2, %xmm2      /* horizontal add: xmm2[63:0] = sum of 4 lanes */

    /* Scalar tail: k = rbx .. m-1 */
    cmp     %rsi, %rax
    jge     .Ldot_done
.Lscalar_tail:
    movsd   (%r8, %rax, 8), %xmm3    /* load A[i][k] */
    mulsd   (%r10, %rax, 8), %xmm3   /* multiply by A[j][k] */
    addsd   %xmm3, %xmm2             /* accumulate */
    inc     %rax
    cmp     %rsi, %rax
    jl      .Lscalar_tail

.Ldot_done:
    /* xmm2 now holds the dot product */
    mulsd   %xmm0, %xmm2             /* multiply by alpha */

    /* Load C[i][j], multiply by beta, add alpha*dot, store back */
    movsd   (%r9, %r11, 8), %xmm3    /* load C[i][j] */
    mulsd   %xmm1, %xmm3             /* multiply by beta */
    addsd   %xmm2, %xmm3             /* add alpha*dot */
    movsd   %xmm3, (%r9, %r11, 8)    /* store C[i][j] */

    /* Advance to next j */
    lea     (%r10, %rsi, 8), %r10    /* r10 += m*8 (next row of A) */
    inc     %r11
    jmp     .Linner

.Lnext_i:
    /* Advance to next row i */
    lea     (%r9, %rdi, 8), %r9      /* r9 += n*8 (next row of C) */
    lea     (%r8, %rsi, 8), %r8      /* r8 += m*8 (next row of A) */
    inc     %rdx
    jmp     .Louter

.Lend_outer:
    pop     %rbx
    vzeroupper
    ret

.size syrk, .-syrk
