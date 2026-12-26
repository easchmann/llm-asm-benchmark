/* bicg: s = A^T * r, q = A * p
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * A is n x m row-major: A[i*m + j].
 * s[j] = sum_i A[i*m+j] * r[i]   (m elements)
 * q[i] = sum_j A[i*m+j] * p[j]   (n elements)
 */

    .text
    .globl  bicg

bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx          /* m */
    mov     %rsi, %r12          /* n */
    mov     %rdx, %r13          /* A */
    mov     %rcx, %r14          /* s (base) */
    mov     %r8,  %r15          /* q */
    /* p is already in %r9 */
    mov     56(%rsp), %rbp      /* r (7th argument, on the stack) */

    /* ---- Initialize s[0 .. m-1] to zero (s is output-only) ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %r14, %r10
    mov     %rbx, %r11
    shr     $2, %r11
    jz      .Lz_tail
    .p2align 4
.Lzero_vec:
    vmovupd %ymm0, (%r10)
    add     $32, %r10
    dec     %r11
    jnz     .Lzero_vec
.Lz_tail:
    mov     %rbx, %r11
    and     $3, %r11
    jz      .Lzero_done
.Lzero_scal:
    vmovsd  %xmm0, (%r10)
    add     $8, %r10
    dec     %r11
    jnz     .Lzero_scal
.Lzero_done:

    /* ---- Main loop over rows i = 0 .. n-1 ---- */
    .p2align 4
.Lrow_loop:
    xor     %r10d, %r10d        /* byte offset j*8 within the row */
    mov     %r13, %rax          /* current row of A */
    mov     %r14, %rdi          /* running pointer into s */
    vxorpd  %xmm2, %xmm2, %xmm2 /* vector accumulator for q[i] */

    /* vectorized part: 4 doubles per iteration */
    mov     %rbx, %r11
    shr     $2, %r11
    jz      .Ltail
    .p2align 4
.Lvec:
    vmovupd (%rax), %ymm0              /* A[i][j .. j+3] */
    vmovupd (%r9,%r10), %ymm1          /* p[j .. j+3] */
    vfmadd231pd %ymm0, %ymm1, %ymm2    /* ymm2 += A*p  (q[i] dot) */
    vbroadcastsd (%rbp), %ymm4         /* r[i] */
    vmovupd (%rdi), %ymm3              /* s[j .. j+3] */
    vfmadd231pd %ymm0, %ymm4, %ymm3    /* ymm3 += r[i]*A  (s update) */
    vmovupd %ymm3, (%rdi)
    add     $32, %rax
    add     $32, %rdi
    add     $32, %r10
    dec     %r11
    jnz     .Lvec

.Ltail:
    /* scalar remainder (m & 3 elements): both s-update and q dot */
    mov     %rbx, %r11
    and     $3, %r11
    jz      .Lrow_end
    vxorpd  %xmm5, %xmm5, %xmm5        /* scalar dot accumulator for q[i] */
    movsd   (%rbp), %xmm7              /* r[i] */
    .p2align 4
.Lscal:
    movsd   (%rax), %xmm0              /* A[i][j] */
    movsd   (%r9,%r10), %xmm2          /* p[j] */
    mulsd   %xmm0, %xmm2               /* A[i][j] * p[j] */
    addsd   %xmm2, %xmm5               /* accumulate q[i] partial */
    mulsd   %xmm7, %xmm0               /* A[i][j] * r[i] */
    movsd   (%rdi), %xmm1              /* s[j] */
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdi)
    add     $8, %rax
    add     $8, %rdi
    add     $8, %r10
    dec     %r11
    jnz     .Lscal

.Lrow_end:
    /* horizontal sum of the q[i] vector accumulator + scalar remainder */
    vextractf128 $1, %ymm2, %xmm0
    addpd   %xmm2, %xmm0
    addpd   %xmm5, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0        /* total dot product in low lane */
    movsd   %xmm0, (%r15)              /* q[i] */
    add     $8, %r15
    add     $8, %rbp                   /* advance r to r[i+1] */
    lea     (%r13,%rbx,8), %r13        /* advance A to row i+1 */
    dec     %r12
    jnz     .Lrow_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
