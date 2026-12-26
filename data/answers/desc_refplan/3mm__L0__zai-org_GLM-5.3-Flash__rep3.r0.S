/* call-id: 410797 */
    .text
    .globl  mm3
    .type   mm3, @function

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Register map on entry (System V):
 *   ni = %rdi, nj = %rsi, nk = %rdx, nl = %rcx, nm = %r8, E = %r9
 *   A = 8(%rsp), B = 16(%rsp), F = 24(%rsp),
 *   C = 32(%rsp), D = 40(%rsp), G = 48(%rsp)
 *
 * After pushing 6 callee-saved registers (48 bytes), the stack
 * arguments are found at 56, 64, 72, 80, 88, 96(%rsp).
 */

/*
 * MATMUL X, Y, Z, PB, RB, QB
 *
 * Computes X = Y * Z where X is p x q, Y is p x r, Z is r x q
 * (all row-major doubles).
 *   X  : source expression for pointer to X (register or stack slot)
 *   Y  : source expression for pointer to Y
 *   Z  : source expression for pointer to Z
 *   PB : register holding p (row count of X and Y)
 *   RB : register holding r (dot-product length / row stride of Z,
 *        column count of Y)
 *   QB : register holding q (row stride of X, row stride of Z,
 *        column count of X and Y)
 *
 * Register usage inside the expansion:
 *   %rbx : row index i
 *   %r13 : pointer to row i of X (advances 8*q per row)
 *   %r14 : pointer to row i of Y (advances 8*r per row)
 *   %rbp : inner index k
 *   %r15 : pointer to current row of Z (advances 8*q per k)
 *   %r12 : start of Z
 *   %rax : column index j
 *   %r10 : q & -4 (vectorized column count)
 *   %ymm0: broadcast of Y[i][k], %ymm1/%ymm2 temporaries
 */
    .macro MATMUL X, Y, Z, PB, RB, QB
    mov     \QB, %r10
    and     $-4, %r10
    mov     \Z, %r12
    mov     \X, %r13
    mov     \Y, %r14
    xor     %ebx, %ebx
.L\@row:
    cmp     \PB, %rbx
    jge     .L\@done
    /* zero row i of X */
    xor     %eax, %eax
.L\@zv:
    cmp     %r10, %rax
    jae     .L\@zs
    vxorpd  %ymm1, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    add     $4, %rax
    jmp     .L\@zv
.L\@zs:
    cmp     \QB, %rax
    jae     .L\@kh
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    inc     %rax
    jmp     .L\@zs
.L\@kh:
    xor     %ebp, %ebp
.L\@kloop:
    cmp     \RB, %rbp
    jge     .L\@rowend
    vbroadcastsd (%r14,%rbp,8), %ymm0
    mov     %r12, %r15
    xor     %eax, %eax
.L\@jv:
    cmp     %r10, %rax
    jae     .L\@js
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  (%r15,%rax,8), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    add     $4, %rax
    jmp     .L\@jv
.L\@js:
    cmp     \QB, %rax
    jae     .L\@kinc
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    inc     %rax
    jmp     .L\@js
.L\@kinc:
    lea     (%r15,\QB,8), %r15
    inc     %rbp
    jmp     .L\@kloop
.L\@rowend:
    lea     (%r13,\QB,8), %r13
    lea     (%r14,\RB,8), %r14
    inc     %rbx
    jmp     .L\@row
.L\@done:
    .endm

mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* E (ni x nj) = A (ni x nk) * B (nk x nj) */
    MATMUL  %r9, 56(%rsp), 64(%rsp), %rdi, %rdx, %rsi

    /* F (nj x nl) = C (nj x nm) * D (nm x nl) */
    MATMUL  72(%rsp), 80(%rsp), 88(%rsp), %rsi, %r8, %rcx

    /* G (ni x nl) = E (ni x nj) * F (nj x nl) */
    MATMUL  96(%rsp), %r9, 72(%rsp), %rdi, %rsi, %rcx

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret
.size   mm3, . - mm3
