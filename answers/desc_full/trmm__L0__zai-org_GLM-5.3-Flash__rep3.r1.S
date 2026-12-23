/* void trmm(long m, long n, double alpha, const double *A, double *B)
 * System V AMD64 args: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
 *
 * Computes, for each row i (processed in increasing order; rows k > i are
 * still untouched/original at that point):
 *   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
 * Vectorized over j with 4-wide AVX/AVX2 (256-bit) operations, with a
 * scalar remainder loop for the last n % 4 columns.
 */
    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              /* rbx = m */
    mov     %rsi, %rbp              /* rbp = n */
    mov     %rdx, %r12              /* r12 = A */
    mov     %rcx, %r13              /* r13 = B */
    vbroadcastsd %xmm0, %ymm15      /* ymm15 = alpha broadcast to all lanes */

    xor     %r14d, %r14d            /* r14 = i = 0 */
.Lrow_loop:
    /* r9 = B + (i*n) * 8   (row base of B) */
    mov     %r14, %rax
    imul    %rbp, %rax
    lea     (%r13,%rax,8), %r9

    /* r10 = A + ((i+1)*m + i) * 8   (first element A[i+1][i]) */
    lea     1(%r14), %rax
    imul    %rbx, %rax
    add     %r14, %rax
    lea     (%r12,%rax,8), %r10

    /* r11 = m*8  (row stride of A in bytes) */
    mov     %rbx, %r11
    shl     $3, %r11
    /* rdi = n*8  (row stride of B in bytes) */
    mov     %rbp, %rdi
    shl     $3, %rdi

    /* r8 = m - i - 1  (number of k iterations) */
    mov     %rbx, %r8
    sub     %r14, %r8
    dec     %r8

    /* rdx = (n & ~3) * 8 : vector-part byte limit */
    mov     %rbp, %rdx
    and     $-4, %rdx
    shl     $3, %rdx

    xor     %esi, %esi              /* rsi = column byte offset jj */

    test    %rdx, %rdx
    jz      .Lrem

    /* ---- vector part: 4 columns at a time ---- */
.Lvec_col:
    vmovupd (%r9,%rsi), %ymm0    /* acc = B[i][j..j+3] */
    mov     %r10, %rcx           /* pointer to A[k][i] */
    mov     %r8, %rax            /* k-loop counter */
    lea     (%r9,%rdi), %r15     /* pointer to B[k][j] */
    test    %rax, %rax
    jz      .Lv_store
.Lv_k:
    vbroadcastsd (%rcx), %ymm1   /* broadcast A[k][i] */
    vmulpd  (%r15,%rsi), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     %r11, %rcx           /* next A row */
    add     %rdi, %r15           /* next B row */
    dec     %rax
    jnz     .Lv_k
.Lv_store:
    vmulpd  %ymm15, %ymm0, %ymm0 /* scale by alpha */
    vmovupd %ymm0, (%r9,%rsi)
    add     $32, %rsi
    cmp     %rdx, %rsi
    jb      .Lvec_col

    /* ---- scalar remainder: remaining n % 4 columns ---- */
.Lrem:
    cmp     %rdi, %rsi
    jae     .Lnext_row
.Ls_col:
    vmovsd  (%r9,%rsi), %xmm0    /* acc = B[i][j] */
    mov     %r10, %rcx
    mov     %r8, %rax
    lea     (%r9,%rdi), %r15
    test    %rax, %rax
    jz      .Ls_store
.Ls_k:
    vmovsd  (%rcx), %xmm1         /* A[k][i] */
    vmulsd  (%r15,%rsi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     %r11, %rcx
    add     %rdi, %r15
    dec     %rax
    jnz     .Ls_k
.Ls_store:
    vmulsd  %xmm15, %xmm0, %xmm0  /* scale by alpha (low lane of ymm15) */
    vmovsd  %xmm0, (%r9,%rsi)
    add     $8, %rsi
    cmp     %rdi, %rsi
    jb      .Ls_col

.Lnext_row:
    inc     %r14
    cmp     %rbx, %r14
    jb      .Lrow_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
.size   trmm, .-trmm
