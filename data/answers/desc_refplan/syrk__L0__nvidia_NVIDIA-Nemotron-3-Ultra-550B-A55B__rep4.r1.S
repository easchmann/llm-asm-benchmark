/*  SYRK implementation for x86-64 with AVX2.
    Computes C := beta*C + alpha*A*A^T  (lower triangle only)
    C is n x n row-major, A is n x m row-major.
    Only entries with j <= i are updated. */

.section .text
.globl  syrk
.type   syrk, @function
syrk:
    /* --- prologue -------------------------------------------------- */
    push    %rbx                    /* rbx is callee-saved */

    /* --- register setup ------------------------------------------- */
    /* rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A */

    mov     %rsi, %rbx              /* rbx = m */
    and     $-4, %rbx               /* rbx = m & -4  (vector loop limit) */

    mov     %rdx, %r9               /* r9 = current row of C (starts at C) */
    xor     %rdx, %rdx              /* rdx = i = 0 */
    mov     %rcx, %r8               /* r8 = row i of A (starts at A) */

    /* ===============================================================
       Outer loop over i = 0 .. n-1
       =============================================================== */
.Louter:
    cmp     %rdi, %rdx              /* if i >= n break */
    jge     .Lend_outer

    mov     %rcx, %r10              /* r10 = row j of A (reset to A for each i) */
    xor     %r11, %r11              /* r11 = j = 0 */

    /* ===============================================================
       Inner loop over j = 0 .. i
       =============================================================== */
.Linner:
    cmp     %rdx, %r11              /* if j > i break */
    jg      .Lend_inner

    /* ---- dot product of A[i] and A[j] (length m) ---------------- */
    vxorpd  %ymm2, %ymm2, %ymm2     /* ymm2 = 0 (vector accumulator) */
    xor     %rax, %rax              /* rax = k = 0 */

    /* vector part (4 doubles per iteration) */
    test    %rbx, %rbx
    je      .Lreduce_vector         /* skip if m < 4 */

.Lvector:
    vmovupd (%r8,%rax,8), %ymm3     /* load 4 doubles from A[i][k] */
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3  /* multiply by A[j][k] */
    vaddpd  %ymm3, %ymm2, %ymm2     /* accumulate */
    add     $4, %rax                /* k += 4 */
    cmp     %rbx, %rax
    jl      .Lvector

    /* reduce vector accumulator to scalar in xmm2 */
.Lreduce_vector:
    vextractf128 $1, %ymm2, %xmm3   /* high 128 bits */
    vaddpd  %xmm3, %xmm2, %xmm2     /* add high to low */
    vhaddpd %xmm2, %xmm2, %xmm2     /* hadd -> sum in xmm2[0] */

    /* scalar tail */
    cmp     %rsi, %rax              /* if k >= m done */
    jge     .Ldot_done

    vxorpd  %xmm3, %xmm3, %xmm3     /* xmm3 = scalar accumulator */

.Lscalar_loop:
    vmovsd  (%r8,%rax,8), %xmm4     /* load A[i][k] */
    vmulsd  (%r10,%rax,8), %xmm4, %xmm4  /* multiply by A[j][k] */
    vaddsd  %xmm4, %xmm3, %xmm3     /* accumulate in xmm3 */
    inc     %rax
    cmp     %rsi, %rax
    jl      .Lscalar_loop

    vaddsd  %xmm3, %xmm2, %xmm2     /* add scalar tail to vector sum */

.Ldot_done:
    /* ---- update C[i][j] = beta*C[i][j] + alpha*dot -------------- */
    vmovsd  (%r9,%r11,8), %xmm3     /* load C[i][j] */
    vmulsd  %xmm1, %xmm3, %xmm3     /* * beta */
    vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * dot */
    vaddsd  %xmm2, %xmm3, %xmm3     /* beta*C + alpha*dot */
    vmovsd  %xmm3, (%r9,%r11,8)     /* store */

    /* next j */
    inc     %r11
    lea     (%r10,%rsi,8), %r10     /* r10 += m*8 (next row of A) */
    jmp     .Linner

.Lend_inner:
    /* next i */
    inc     %rdx
    lea     (%r9,%rdi,8), %r9       /* r9 += n*8 (next row of C) */
    lea     (%r8,%rsi,8), %r8       /* r8 += m*8 (next row of A) */
    jmp     .Louter

.Lend_outer:
    /* --- epilogue -------------------------------------------------- */
    pop     %rbx
    vzeroupper
    ret

.size   syrk, .-syrk
