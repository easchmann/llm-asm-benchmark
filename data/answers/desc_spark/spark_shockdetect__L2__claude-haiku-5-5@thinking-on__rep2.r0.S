/* spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * q layout: cell k (k = i+1, i = -1..n) starts at q + 56*k bytes.
 * Fields (8 bytes each): 0 rho, 8 u, 16 v, 24 w, 32 p, 40 gamma, 48 e.
 *
 * Pass 1 fills a stack buffer cbuf[k] = c of cell k-1, for k = 0..n+1.
 * Pass 2 evaluates the shock flag for cells i = 0..n-1.
 * Only SSE2 scalar instructions are used. No calls are made.
 */

    .text
    .globl spark_shockdetect
    .type  spark_shockdetect, @function

spark_shockdetect:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              /* rbx = n */
    mov     %rsi, %r12              /* r12 = q */
    mov     %rdx, %r13              /* r13 = shock */
    movapd  %xmm0, %xmm15           /* xmm15 = tiny */

    /* Allocate cbuf of (n+2) doubles, rounded up to 16 bytes */
    lea     2(%rbx), %rax
    shl     $3, %rax
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, %r14              /* r14 = cbuf */

    /* Pass 1: c_k = sqrt(gamma*p / max(rho, tiny)) for k = 0..n+1 */
    xor     %ecx, %ecx
1:
    lea     2(%rbx), %rax
    cmp     %rax, %rcx
    jae     2f
    imul    $56, %rcx, %rdx
    add     %r12, %rdx              /* rdx = cell k pointer */
    movsd   (%rdx), %xmm2           /* rho */
    maxsd   %xmm15, %xmm2           /* max(rho, tiny) */
    movsd   32(%rdx), %xmm0         /* p */
    mulsd   40(%rdx), %xmm0         /* gamma * p */
    divsd   %xmm2, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    inc     %rcx
    jmp     1b
2:

    /* Pass 2: shock detection for cells i = 0..n-1 (cell k = i+1) */
    movsd   .Lhalf(%rip), %xmm8     /* 0.5 */
    movsd   .Lneg01(%rip), %xmm9    /* -0.1 */
    xor     %ecx, %ecx              /* i */
    lea     56(%r12), %rdx          /* cell k = 1 pointer */
    lea     8(%r14), %r15           /* cbuf entry for k = 1 */
3:
    cmp     %rbx, %rcx
    jae     4f

    /* p_min = min(pL, p, pR) -> xmm0 */
    movsd   -24(%rdx), %xmm0        /* pL (offset 32 of cell k-1) */
    movsd   32(%rdx), %xmm1         /* p  */
    movsd   88(%rdx), %xmm2         /* pR (offset 32 of cell k+1) */
    minsd   %xmm1, %xmm0
    minsd   %xmm2, %xmm0

    /* c_min = min(cL, c, cR) -> xmm3 */
    movsd   -8(%r15), %xmm3
    movsd   (%r15), %xmm4
    movsd   8(%r15), %xmm5
    minsd   %xmm4, %xmm3
    minsd   %xmm5, %xmm3

    /* G = |0.5*(pR - pL)| -> xmm6 */
    movsd   88(%rdx), %xmm6
    subsd   -24(%rdx), %xmm6        /* d = pR - pL */
    pxor    %xmm7, %xmm7
    subsd   %xmm6, %xmm7            /* -d */
    maxsd   %xmm7, %xmm6            /* |d| */
    mulsd   %xmm8, %xmm6            /* G */

    /* hp = 0.5 * p_min -> xmm0 */
    mulsd   %xmm8, %xmm0

    /* D = 0.5*(uR - uL) -> xmm10 */
    movsd   64(%rdx), %xmm10        /* uR (offset 8 of cell k+1) */
    subsd   -48(%rdx), %xmm10       /* uL (offset 8 of cell k-1) */
    mulsd   %xmm8, %xmm10           /* D */

    /* tc = -0.1 * c_min -> xmm3 */
    mulsd   %xmm9, %xmm3

    xor     %eax, %eax
    xor     %r8d, %r8d
    ucomisd %xmm0, %xmm6            /* G >= hp ? (CF=0, unordered gives 0) */
    setae   %al
    ucomisd %xmm10, %xmm3           /* tc >= D  <=>  D <= tc */
    setae   %r8b
    and     %r8d, %eax
    mov     %rax, (%r13)

    add     $56, %rdx
    add     $8, %r15
    add     $8, %r13
    inc     %rcx
    jmp     3b
4:

    /* Epilogue */
    lea     -40(%rbp), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
.Lneg01:
    .double -0.1

    .section .note.GNU-stack,"",@progbits
