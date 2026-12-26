/* heat3d.S
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * SysV x86-64 calling convention:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * Runs tsteps steps of:
 *   B = A + 0.125 * ( sum_of_6_neighbors(A) - 6*A )   on interior points
 *   A = B + 0.125 * ( sum_of_6_neighbors(B) - 6*B )   on interior points
 */

    .section .rodata
    .align 8
c0125:
    .double 0.125
c6:
    .double 6.0

    .text
    .globl heat3d
    .type heat3d,@function

/*
 * DO_PASS src_base, dst_base
 *
 * Reads n in r12, computes B (resp A) from A (resp B) for all interior
 * points 1 <= i,j,k <= n-2.
 *
 * Register usage inside the macro (all caller-saved, no save needed):
 *   r9  = n*n            (element stride for i, positive)
 *   r8  = -(n*n)          (element stride for i, negative)
 *   r11 = -n              (element stride for j, negative)
 *   r12 = n                (element stride for j, positive) -- persistent
 *   rdi = i
 *   rsi = j
 *   rdx = k
 *   rax = scratch / idx
 *   r10 = pointer to src center element
 *   rcx = pointer to dst center element
 *
 * xmm14 = 0.125 constant, xmm15 = 6.0 constant (loaded once, persistent)
 */
    .macro DO_PASS src_base, dst_base
    mov   %r12, %r9
    imul  %r12, %r9              /* r9 = n*n */
    mov   %r9, %r8
    neg   %r8                    /* r8 = -(n*n) */
    mov   %r12, %r11
    neg   %r11                   /* r11 = -n */

    mov   $1, %rdi                /* i = 1 */
.Lpass_i_\@:
    lea   -2(%r12), %rax
    cmp   %rax, %rdi
    jg    .Lpass_i_end_\@

    mov   $1, %rsi                /* j = 1 */
.Lpass_j_\@:
    lea   -2(%r12), %rax
    cmp   %rax, %rsi
    jg    .Lpass_j_end_\@

    mov   $1, %rdx                /* k = 1 */
.Lpass_k_\@:
    lea   -2(%r12), %rax
    cmp   %rax, %rdx
    jg    .Lpass_k_end_\@

    /* idx = (i*n + j)*n + k */
    mov   %rdi, %rax
    imul  %r12, %rax
    add   %rsi, %rax
    imul  %r12, %rax
    add   %rdx, %rax

    lea   (\src_base,%rax,8), %r10
    lea   (\dst_base,%rax,8), %rcx

    movsd (%r10), %xmm0                 /* center */

    movsd (%r10,%r9,8), %xmm1           /* i+1 */
    movsd (%r10,%r8,8), %xmm2           /* i-1 */
    addsd %xmm2, %xmm1

    movsd (%r10,%r12,8), %xmm2          /* j+1 */
    movsd (%r10,%r11,8), %xmm3          /* j-1 */
    addsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    movsd 8(%r10), %xmm2                /* k+1 */
    movsd -8(%r10), %xmm3               /* k-1 */
    addsd %xmm3, %xmm2
    addsd %xmm2, %xmm1                  /* xmm1 = sum of 6 neighbors */

    movapd %xmm0, %xmm4
    mulsd  %xmm15, %xmm4                /* 6*center */
    subsd  %xmm4, %xmm1                 /* neighbor_sum - 6*center */

    mulsd  %xmm14, %xmm1                /* *0.125 */
    addsd  %xmm1, %xmm0                 /* center + 0.125*(...) */

    movsd  %xmm0, (%rcx)

    inc   %rdx
    jmp   .Lpass_k_\@
.Lpass_k_end_\@:

    inc   %rsi
    jmp   .Lpass_j_\@
.Lpass_j_end_\@:

    inc   %rdi
    jmp   .Lpass_i_\@
.Lpass_i_end_\@:
    .endm

heat3d:
    push  %r12
    push  %r13
    push  %r14
    push  %r15

    mov   %rsi, %r12      /* n */
    mov   %rdx, %r13      /* A */
    mov   %rcx, %r14      /* B */
    mov   %rdi, %r15      /* tsteps */

    movsd c0125(%rip), %xmm14
    movsd c6(%rip), %xmm15

    test  %r15, %r15
    jz    .Ldone

.Lt_loop:
    DO_PASS %r13, %r14    /* A -> B */
    DO_PASS %r14, %r13    /* B -> A */

    dec   %r15
    jnz   .Lt_loop

.Ldone:
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    ret

    .size heat3d, .-heat3d
