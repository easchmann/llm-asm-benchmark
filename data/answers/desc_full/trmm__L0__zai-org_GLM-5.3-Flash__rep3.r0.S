/* void trmm(long m, long n, double alpha, const double *A, double *B)
 * Caller-saved args: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
 *
 * Computes, for each row i (processed in increasing order; rows k>i are
 * still untouched/original at that point):
 *   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
 * Vectorized over j with 4-wide AVX/AVX2 (256-bit) operations, with a
 * scalar remainder loop for the last n % 4 columns.
 */
    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    mov     rbx, rdi            /* rbx = m */
    mov     rbp, rsi            /* rbp = n */
    mov     r12, rdx            /* r12 = A */
    mov     r13, rcx            /* r13 = B */
    vbroadcastsd ymm15, xmm0    /* ymm15 = alpha broadcast to all lanes */

    xor     r14d, r14d          /* r14 = i = 0 */
.Lrow_loop:
    /* r9 = B + (i*n) * 8   (row base of B) */
    mov     rax, r14
    imul    rax, rbp
    lea     r9,  [r13 + rax*8]

    /* r10 = A + ((i+1)*m + i) * 8   (first element A[i+1][i]) */
    lea     rax, [r14 + 1]
    imul    rax, rbx
    add     rax, r14
    lea     r10, [r12 + rax*8]

    /* r11 = m*8  (row stride of A in bytes) */
    mov     r11, rbx
    shl     r11, 3
    /* rdi = n*8  (row stride of B in bytes) */
    mov     rdi, rbp
    shl     rdi, 3

    /* r8 = m - i - 1  (number of k iterations) */
    mov     r8, rbx
    sub     r8, r14
    dec     r8

    /* rdx = (n & ~3) * 8 : vector-part limit in bytes */
    mov     rdx, rbp
    and     rdx, -4
    shl     rdx, 3

    xor     esi, esi            /* rsi = column byte offset jj */

    /* ---- vector part: 4 columns at a time ---- */
.Lvec_col:
    vmovupd ymm0, [r9 + rsi]    /* acc = B[i][j..j+3] */
    mov     rcx, r10            /* pointer to A[k][i] */
    mov     rax, r8             /* k-loop counter */
    lea     r15, [r9 + rdi]     /* pointer to B[k][j] */
    test    rax, rax
    jz      .Lv_store
.Lv_k:
    vbroadcastsd ymm1, [rcx]    /* broadcast A[k][i] */
    vmulpd  ymm1, ymm1, [r15 + rsi]
    vaddpd  ymm0, ymm0, ymm1
    add     rcx, r11            /* next A row */
    add     r15, rdi            /* next B row */
    dec     rax
    jnz     .Lv_k
.Lv_store:
    vmulpd  ymm0, ymm0, ymm15   /* scale by alpha */
    vmovupd [r9 + rsi], ymm0
    add     rsi, 32
    cmp     rsi, rdx
    jb      .Lvec_col

    /* ---- scalar remainder: remaining n % 4 columns ---- */
    cmp     rsi, rdi
    jae     .Lnext_row
.Ls_col:
    vmovsd  xmm0, [r9 + rsi]    /* acc = B[i][j] */
    mov     rcx, r10
    mov     rax, r8
    lea     r15, [r9 + rdi]
    test    rax, rax
    jz      .Ls_store
.Ls_k:
    vmovsd  xmm1, [rcx]         /* A[k][i] */
    vmulsd  xmm1, xmm1, [r15 + rsi]
    vaddsd  xmm0, xmm0, xmm1
    add     rcx, r11
    add     r15, rdi
    dec     rax
    jnz     .Ls_k
.Ls_store:
    vmulsd  xmm0, xmm0, xmm15   /* scale by alpha (low lane of ymm15) */
    vmovsd  [r9 + rsi], xmm0
    add     rsi, 8
    cmp     rsi, rdi
    jb      .Ls_col

.Lnext_row:
    inc     r14
    cmp     r14, rbx
    jb      .Lrow_loop

    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret
.size   trmm, .-trmm
