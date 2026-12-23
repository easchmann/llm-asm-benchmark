/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * Computes B <- alpha * (A^T * B), where A is unit lower triangular
 * (diagonal taken as 1, only strictly-lower entries A[k][i] with k>i are
 * read).  A, B are row-major.  B is updated in place, row by row from
 * top (i=0) to bottom: for row i,
 *
 *   new_B[i][j] = alpha * ( B[i][j] + SUM_{k=i+1..m-1} A[k][i] * B[k][j] )
 *
 * GNU as, AT&T syntax, x86-64 System V, AVX1 + SSE2 (no AVX-512, no FMA).
 */

    .text
    .globl  trmm
    .type   trmm, @function

trmm:
    /* Prologue: save callee-saved regs; 8-byte slot for alpha. */
    push    %rbp
    push    %r15
    push    %rbx
    push    %r12
    push    %r13
    sub     $8, %rsp
    movsd   %xmm0, (%rsp)           /* spill alpha to the stack slot  */

    /* Argument setup
     *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
     */
    mov     %rdi, %r10              /* r10 = m                        */
    mov     %rsi, %r9
    shl     $3, %r9                 /* r9  = 8n (B row stride, bytes) */
    mov     %rsi, %r12
    shr     $2, %r12                /* r12 = n >> 2  (full ymm blocks)*/
    mov     %rsi, %r13
    and     $3, %r13                /* r13 = n & 3   (tail elements)  */
    mov     %rcx, %r15              /* r15 = B base                   */
    /* rdx keeps A base for the whole function */
    xor     %ebx, %ebx              /* rbx = i = 0                    */

.Louter:
    /* --- per-i setup ------------------------------------------------ */
    mov     %r12, %rbp
    shl     $5, %rbp                /* rbp = (n>>2)*32 byte limit     */

    mov     %rbx, %rdi
    imul    %r9, %rdi
    add     %r15, %rdi              /* rdi = B + i*(8n)  : row i base */

    lea     (%rdi,%r9), %rsi        /* rsi = row (i+1) base           */

    mov     %r10, %rcx
    sub     %rbx, %rcx
    dec     %rcx                    /* rcx = k trip count = m-1-i     */

    /* rax = &A(i+1, i) = A + 8*((m+1)*i + m) */
    lea     1(%r10), %rax
    imul    %rbx, %rax
    add     %r10, %rax
    lea     (%rdx,%rax,8), %rax

    test    %rcx, %rcx
    jz      .Lalpha                 /* no k's: only scale row i       */

.Lkloop:
    /* ymm1 = [fac, fac, fac, fac], fac = A(k,i); low xmm = [fac, fac] */
    vbroadcastsd (%rax), %ymm1

    xor     %r11, %r11              /* r11 = byte offset within row   */
    /* Vector j loop: WHILE r11 < rbp (compare at top so a zero-count
       loop never executes a 32-byte load/store when n < 4).            */
    jmp     .Lkvec_test
.Lkvec:
    vmovupd (%rdi,%r11), %ymm2
    vmovupd (%rsi,%r11), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r11)
    add     $32, %r11
.Lkvec_test:
    cmp     %rbp, %r11
    jb      .Lkvec

    /* 2-element tail (SSE2, unaligned moves only: legacy SSE arithmetic
       with memory operands requires alignment, so load first) */
    test    $2, %r13
    jz      .Lkt1
    movupd  (%rsi,%r11), %xmm3
    mulpd   %xmm1, %xmm3
    movupd  (%rdi,%r11), %xmm4
    addpd   %xmm4, %xmm3
    movupd  %xmm3, (%rdi,%r11)
    add     $16, %r11
.Lkt1:
    /* 1-element tail */
    test    $1, %r13
    jz      .Lknext
    movsd   (%rsi,%r11), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   (%rdi,%r11), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%rdi,%r11)
.Lknext:
    /* next k: next A(k,i) is 8m bytes down column i; next row of B    */
    lea     (%rax,%r10,8), %rax
    lea     (%rsi,%r9), %rsi
    dec     %rcx
    jnz     .Lkloop

.Lalpha:
    /* scale row i by alpha (ymm1 broadcast; low xmm = [alpha, alpha]) */
    vbroadcastsd (%rsp), %ymm1

    xor     %r11, %r11
    jmp     .Lavec_test
.Lavec:
    vmovupd (%rdi,%r11), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r11)
    add     $32, %r11
.Lavec_test:
    cmp     %rbp, %r11
    jb      .Lavec

    test    $2, %r13
    jz      .Lat1
    movupd  (%rdi,%r11), %xmm2
    mulpd   %xmm1, %xmm2
    movupd  %xmm2, (%rdi,%r11)
    add     $16, %r11
.Lat1:
    test    $1, %r13
    jz      .Ladone
    movsd   (%rdi,%r11), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi,%r11)
.Ladone:
    inc     %rbx
    cmp     %r10, %rbx
    jb      .Louter

    vzeroupper
    add     $8, %rsp
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %r15
    pop     %rbp
    ret

    .size   trmm, .-trmm
