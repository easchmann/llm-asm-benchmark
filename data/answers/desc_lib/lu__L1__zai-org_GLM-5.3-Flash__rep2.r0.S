/*  long lu(long n, double *A, long *ipiv)

    LU factorization with partial pivoting, following the given pseudocode
    exactly.

    System V AMD64 arguments:
        rdi = n,  rsi = A,  rdx = ipiv
    Return value (info) in rax.

    Register usage:
        rbx = row stride in bytes (n*8)
        rbp = info
        r12 = k  (column loop counter)
        r13 = n
        r14 = A
        r15 = ipiv
        rax, rcx, rdx, rsi, r8..r11, xmm/ymm = temporaries
*/
    .text
    .globl  lu
    .type   lu, @function
    .align  16
lu:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                /* keep stack 16-byte aligned */

    mov     %rdi, %r13              /* n   */
    mov     %rsi, %r14              /* A   */
    mov     %rdx, %r15              /* ipiv*/
    mov     %r13, %rbx
    shl     $3, %rbx                /* stride in bytes = n * 8 */
    xor     %r12d, %r12d            /* k = 0 */
    xor     %ebp, %ebp              /* info = 0 */

.Lcol_loop:
    cmp     %r13, %r12
    jae     .Ldone

    /* ---------------- pivot search ----------------
       p <- smallest i >= k with maximal |A[i][k]|     */
    mov     %r12, %rax
    imul    %rbx, %rax
    lea     (%r14,%rax), %r10
    lea     (%r10,%r12,8), %r10     /* r10 = &A[k][k] */
    vmovsd  (%r10), %xmm0
    vandpd  AbsMask(%rip), %xmm0, %xmm0     /* |A[k][k]| */
    mov     %r12, %r9               /* p = k */
    lea     1(%r12), %r11           /* i = k+1 */
    add     %rbx, %r10              /* r10 = &A[k+1][k] */
.Lpiv_loop:
    cmp     %r13, %r11
    jae     .Lpiv_done
    vmovsd  (%r10), %xmm1
    vandpd  AbsMask(%rip), %xmm1, %xmm1
    vcomisd %xmm0, %xmm1            /* compare |candidate| with best */
    jbe     .Lpiv_next              /* keep strictly-greater rule */
    vmovapd %xmm1, %xmm0
    mov     %r11, %r9               /* p = i */
.Lpiv_next:
    inc     %r11
    add     %rbx, %r10
    jmp     .Lpiv_loop
.Lpiv_done:
    mov     %r9, (%r15,%r12,8)      /* ipiv[k] = p */

    /* -------- load pivot value A[p][k] -------- */
    mov     %r9, %rax
    imul    %rbx, %rax
    add     %r14, %rax
    lea     (%rax,%r12,8), %rdx     /* rdx = &A[p][k] */
    vmovsd  (%rdx), %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vcomisd %xmm3, %xmm2
    jne     .Ldo_swap               /* A[p][k] != 0 */

    /* zero pivot: info <- k+1 if info still 0 */
    test    %ebp, %ebp
    jnz     .Lupdate
    lea     1(%r12), %rbp
    jmp     .Lupdate

.Ldo_swap:
    /* -------- swap rows k and p (all n columns) -------- */
    mov     %r12, %rax
    imul    %rbx, %rax
    lea     (%r14,%rax), %r10       /* row k   */
    mov     %r9, %rax
    imul    %rbx, %rax
    lea     (%r14,%rax), %r11       /* row p   */
    xor     %ecx, %ecx
.Lswap_loop:
    cmp     %r13, %rcx
    jae     .Lswap_done
    vmovsd  (%r10,%rcx,8), %xmm4
    vmovsd  (%r11,%rcx,8), %xmm5
    vmovsd  %xmm5, (%r10,%rcx,8)
    vmovsd  %xmm4, (%r11,%rcx,8)
    inc     %rcx
    jmp     .Lswap_loop
.Lswap_done:
    /* -------- A[i][k] /= A[k][k] for i = k+1 .. n-1 -------- */
    lea     1(%r12), %rax
    imul    %rbx, %rax
    lea     (%r14,%rax), %r10       /* &A[k+1][0] */
    lea     (%r10,%r12,8), %r10     /* &A[k+1][k] */
    mov     %r13, %rcx
    sub     %r12, %rcx
    dec     %rcx                    /* count = n-k-1 */
    jle     .Lupdate
.Ldiv_loop:
    vmovsd  (%r10), %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10)
    add     %rbx, %r10
    dec     %rcx
    jne     .Ldiv_loop

.Lupdate:
    /* -------- A[i][j] -= A[i][k]*A[k][j] for i,j > k -------- */
    lea     1(%r12), %rsi
    shl     $3, %rsi                /* byte offset of column k+1 */
    mov     %r12, %r8               /* i = k (incremented below) */
.Li_loop:
    inc     %r8
    cmp     %r13, %r8
    jae     .Lcol_next

    /* aik = A[i][k], broadcast to all lanes of ymm0 */
    mov     %r8, %rax
    imul    %rbx, %rax
    add     %r14, %rax              /* row i base */
    vmovsd  (%rax,%r12,8), %xmm0    /* A[i][k] */
    vmovsd  %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0

    add     %rsi, %rax              /* &A[i][k+1] */
    mov     %r12, %rdx
    imul    %rbx, %rdx
    add     %r14, %rdx
    add     %rsi, %rdx              /* &A[k][k+1] */

    mov     %r13, %rcx
    sub     %r12, %rcx
    dec     %rcx                    /* count = n-k-1 */
    jle     .Li_loop                /* nothing to update */

    mov     %rcx, %r9
    shr     $2, %r9
    je      .Lu_scalar
.Lu_vector:
    vmovupd (%rdx), %ymm1           /* A[k][j..j+3] */
    vmulpd  %ymm0, %ymm1, %ymm1     /* aik * A[k][j..j+3] */
    vmovupd (%rax), %ymm2           /* A[i][j..j+3] */
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    add     $32, %rax
    add     $32, %rdx
    dec     %r9
    jne     .Lu_vector
.Lu_scalar:
    mov     %rcx, %r9
    and     $3, %r9
    je      .Li_loop
.Lu_scalar_loop:
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rax), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    add     $8, %rax
    add     $8, %rdx
    dec     %r9
    jne     .Lu_scalar_loop
    jmp     .Li_loop

.Lcol_next:
    inc     %r12
    jmp     .Lcol_loop

.Ldone:
    mov     %rbp, %rax
    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .align 16
AbsMask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .size   lu, .-lu
