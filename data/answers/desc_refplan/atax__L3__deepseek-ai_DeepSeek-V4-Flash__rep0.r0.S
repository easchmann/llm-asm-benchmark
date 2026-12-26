/* atax: y = A^T (A x) */
    .text
    .globl  atax
    .type   atax, @function

atax:
    /* Arguments:
       rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp */

    /* ------------------------------------------------------------------
       1. Clear y (n doubles)
    */
    xor     eax, eax                      /* j = 0 */
    mov     r10, rsi
    and     r10, -4                       /* r11 = n & ~3 */
    je      .Lclear_scalar                /* if n < 4, skip vector loop */

.Lclear_vector:
    vxorpd  ymm0, ymm0, ymm0
    vmovupd [r8 + rax*8], ymm0
    add     rax, 4
    cmp     rax, r10
    jl      .Lclear_vector

.Lclear_scalar:
    cmp     rax, rsi
    jge     .Lloop_rows_init
.Lclear_scalar_loop:
    vxorpd  xmm0, xmm0, xmm0
    vmovsd  [r8 + rax*8], xmm0
    inc     rax
    cmp     rax, rsi
    jl      .Lclear_scalar_loop

.Lloop_rows_init:
    mov     rdi, rdi                      /* row index i = m (as counter) */
    mov     r10, rsi
    and     r10, -4                       /* r11 = n & ~3 */
    mov     r11, r10

    /* rdx = A (current row), r9 = tmp (current output) */

.Lrow_loop:
    test    rdi, rdi
    jle     .Ldone

    /* ---- a. dot product for this row ---- */
    /* s = sum_{j=0}^{n-1} A[i][j] * x[j] */
    xor     eax, eax                      /* j = 0 */
    vxorpd  ymm0, ymm0, ymm0              /* four partial sums */

    /* vector part */
    cmp     rax, r11
    jge     .Ldot_scalar_init
.Ldot_vector:
    vmovupd ymm1, [rdx + rax*8]           /* A[i][j..j+3] */
    vmovupd ymm2, [rcx + rax*8]           /* x[j..j+3] */
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     rax, 4
    cmp     rax, r11
    jl      .Ldot_vector

    /* reduce four lanes to scalar */
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vunpckhpd xmm1, xmm0, xmm0
    vaddsd  xmm0, xmm0, xmm1
    vmovq   rax, xmm0                     /* s0 (scalar) */
    vmovq   xmm0, rax                     /* s0 in xmm0 */

.Ldot_scalar_init:
    /* scalar loop for leftover columns */
    cmp     rax, rsi
    jge     .Lstore_tmp
.Ldot_scalar_loop:
    vmovsd  xmm1, [rdx + rax*8]           /* A[i][j] */
    vmovsd  xmm2, [rcx + rax*8]           /* x[j] */
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    inc     rax
    cmp     rax, rsi
    jl      .Ldot_scalar_loop

.Lstore_tmp:
    /* store s to tmp[i] */
    vmovsd  [r9], xmm0

    /* ---- b. update y[j] += A[i][j] * s for all j ---- */
    /* broadcast s to 4 lanes */
    vbroadcastsd ymm3, [r9]

    xor     eax, eax                      /* j = 0 */

    /* vector part */
    cmp     rax, r11
    jge     .Lupdate_scalar_init
.Lupdate_vector:
    vmovupd ymm4, [rdx + rax*8]           /* A[i][j..j+3] */
    vmulpd  ymm4, ymm4, ymm3              /* * s */
    vmovupd ymm5, [r8 + rax*8]            /* y[j..j+3] */
    vaddpd  ymm5, ymm5, ymm4
    vmovupd [r8 + rax*8], ymm5
    add     rax, 4
    cmp     rax, r11
    jl      .Lupdate_vector

.Lupdate_scalar_init:
    cmp     rax, rsi
    jge     .Lrow_next

.Lupdate_scalar_loop:
    vmovsd  xmm4, [rdx + rax*8]
    vmulsd  xmm4, xmm4, xmm3              /* s from xmm3 low */
    vmovsd  xmm5, [r8 + rax*8]
    vaddsd  xmm5, xmm5, xmm4
    vmovsd  [r8 + rax*8], xmm5
    inc     rax
    cmp     rax, rsi
    jl      .Lupdate_scalar_loop

.Lrow_next:
    /* advance pointers */
    lea     rdx, [rdx + rsi*8]            /* next row */
    add     r9, 8                         /* next tmp element */
    dec     rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   atax, .-atax
