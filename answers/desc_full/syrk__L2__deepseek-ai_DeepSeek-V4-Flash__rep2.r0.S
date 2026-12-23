/* syrk: C = alpha * A * A^T + beta * C  (lower triangle only) */
    .text
    .globl  syrk
    .type   syrk, @function

syrk:
    /* Save callee-saved registers */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Arguments:
       rdi = n
       rsi = m
       xmm0 = alpha
       xmm1 = beta
       rdx = C (n x n, row-major)
       rcx = A (n x m, row-major)   */

    mov     %rdi, %r12              /* n */
    mov     %rsi, %r13              /* m */
    mov     %rdx, %r14              /* C */
    mov     %rcx, %r15              /* A */

    /* If beta == 0.0 and alpha == 1.0, we may skip some multiplies,
       but here we do the general case for simplicity and correctness. */

    /* For each i from 0 to n-1:
         For each j from 0 to i:
           compute sum = sum_{k=0}^{m-1} A[i*m + k] * A[j*m + k]
           C[i*n + j] = alpha * sum + beta * C[i*n + j]   */

    xor     %r8, %r8                /* i = 0 */
.Li_loop:
    cmp     %r12, %r8
    jge     .Ldone

    xor     %r9, %r9                /* j = 0 */
.Lj_loop:
    cmp     %r8, %r9
    jg      .Lnext_i

    /* Compute dot product of row i and row j of A */
    xor     %r10, %r10              /* k = 0 */
    vxorpd  %ymm2, %ymm2, %ymm2    /* accumulator (4 doubles) */

.Lk_loop:
    cmp     %r13, %r10
    jge     .Ldot_done

    /* Load 4 elements from row i: A[i*m + k] */
    mov     %r8, %rax
    imul    %r13, %rax              /* i*m */
    add     %r10, %rax
    lea     (%r15,%rax,8), %rax     /* address of A[i*m+k] */
    vmovupd (%rax), %ymm3

    /* Load 4 elements from row j: A[j*m + k] */
    mov     %r9, %rbx
    imul    %r13, %rbx              /* j*m */
    add     %r10, %rbx
    lea     (%r15,%rbx,8), %rbx     /* address of A[j*m+k] */
    vmovupd (%rbx), %ymm4

    /* Multiply and accumulate */
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    add     $4, %r10
    jmp     .Lk_loop

.Ldot_done:
    /* Horizontal sum of ymm2 */
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2    /* sum in xmm2[0] */

    /* Load C[i*n + j] */
    mov     %r8, %rax
    imul    %r12, %rax              /* i*n */
    add     %r9, %rax
    lea     (%r14,%rax,8), %rax
    vmovsd  (%rax), %xmm3

    /* Compute alpha * dot + beta * C */
    vmulsd  %xmm2, %xmm0, %xmm2    /* alpha * dot */
    vmulsd  %xmm3, %xmm1, %xmm3    /* beta * C */
    vaddsd  %xmm3, %xmm2, %xmm2    /* result */

    /* Store lower triangle */
    vmovsd  %xmm2, (%rax)

    inc     %r9
    jmp     .Lj_loop

.Lnext_i:
    inc     %r8
    jmp     .Li_loop

.Ldone:
    /* Restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   syrk, .-syrk
