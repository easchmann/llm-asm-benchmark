    .text
    .globl  cross_accumulate
    .type   cross_accumulate, @function

/* void cross_accumulate(const double *b, double *v, long n,
                         const double *K, double *u, const double *c)
   rdi = b, rsi = v, rdx = n, rcx = K, r8 = u, r9 = c

   u = u + K*b ,  v = v + K^T*c ,  K is n x n column-major.           */

cross_accumulate:
    test    %rdx, %rdx
    jle     .Lret                   /* n <= 0 : nothing to do        */

    push    %rbx
    push    %r12
    push    %r13

    mov     %rcx, %rax              /* rax = pointer to column j     */
    mov     %rdx, %r11              /* r11 = n                       */
    mov     %rdx, %rbx
    shl     $3, %rbx                /* rbx = n*8 = column stride     */
    mov     %rbx, %rcx
    and     $-32, %rcx              /* rcx = 4-wide byte limit       */
    mov     %rbx, %r13
    and     $-64, %r13              /* r13 = 8-wide byte limit       */
    xor     %r10, %r10              /* r10 = j = 0                   */

.Lcol:
    vbroadcastsd (%rdi,%r10,8), %ymm0   /* ymm0 = b[j] x4            */
    vxorpd  %ymm1, %ymm1, %ymm1         /* dot accumulator 0         */
    vxorpd  %ymm6, %ymm6, %ymm6         /* dot accumulator 1         */
    xor     %r12, %r12                  /* byte offset i*8           */

    /* ---- 8 doubles per iteration ---- */
.L8:
    cmp     %r13, %r12
    jae     .L4
    vmovupd (%rax,%r12), %ymm2          /* K[i..i+3][j]              */
    vmovupd 32(%rax,%r12), %ymm3        /* K[i+4..i+7][j]            */

    vmulpd  %ymm0, %ymm2, %ymm4
    vaddpd  (%r8,%r12), %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%r12)           /* u += K(:,j)*b[j]          */
    vmulpd  %ymm0, %ymm3, %ymm5
    vaddpd  32(%r8,%r12), %ymm5, %ymm5
    vmovupd %ymm5, 32(%r8,%r12)

    vmovupd (%r9,%r12), %ymm4           /* c[i..i+3]                 */
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1         /* dot += K(:,j)*c           */
    vmovupd 32(%r9,%r12), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm6, %ymm6

    add     $64, %r12
    jmp     .L8

    /* ---- 4 doubles per iteration ---- */
.L4:
    cmp     %rcx, %r12
    jae     .Lred
    vmovupd (%rax,%r12), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm4
    vaddpd  (%r8,%r12), %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%r12)
    vmovupd (%r9,%r12), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    add     $32, %r12
    jmp     .L4

    /* ---- reduce the two vector accumulators to one scalar ---- */
.Lred:
    vaddpd  %ymm6, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1         /* xmm1[0] = partial dot     */

    /* ---- scalar tail (fewer than 4 remaining rows) ---- */
.L1:
    cmp     %rbx, %r12
    jae     .Lstore
    vmovsd  (%rax,%r12), %xmm2          /* K[i][j]                   */
    vmulsd  %xmm0, %xmm2, %xmm3
    vaddsd  (%r8,%r12), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%r12)
    vmovsd  (%r9,%r12), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    add     $8, %r12
    jmp     .L1

.Lstore:
    vaddsd  (%rsi,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r10,8)        /* v[j] += dot               */

    add     %rbx, %rax                  /* next column               */
    inc     %r10
    cmp     %r11, %r10
    jb      .Lcol

    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
.Lret:
    ret

    .size   cross_accumulate, .-cross_accumulate
    .section .note.GNU-stack,"",@progbits
