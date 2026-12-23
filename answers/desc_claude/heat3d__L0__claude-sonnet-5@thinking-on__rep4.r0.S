/* heat3d.S - x86-64 SysV implementation of heat3d
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * Register usage (persistent across whole function):
 *   r8  = n
 *   r9  = A
 *   r10 = B
 *   r11 = tsteps countdown
 *   r12 = nn8  = n*n*8   (callee-saved, pushed/popped)
 *   r13 = n8   = n*8     (callee-saved, pushed/popped)
 *   r14 = -nn8            (callee-saved, pushed/popped)
 *   r15 = -n8             (callee-saved, pushed/popped)
 *   rbx = cnt  = n-2      (callee-saved, pushed/popped)
 *
 * xmm8 = 0.125 constant, xmm9 = 0.25 constant (loaded once)
 *
 * One sweep (src -> dst) walks all interior points using pointer
 * arithmetic only (no per-element index multiplication):
 *   result = 0.125 * (sum of 6 neighbours) + 0.25 * center
 * which is algebraically equal to the three 0.125*(n1-2c+n2) terms
 * plus the extra "+ center" term in the specification.
 */

.macro SWEEP SRC, DST, TAG
    mov \SRC, %rdi
    add %r12, %rdi
    add %r13, %rdi
    add $8, %rdi

    mov \DST, %rax
    add %r12, %rax
    add %r13, %rax
    add $8, %rax

    mov %rbx, %rcx
.Li_loop_\TAG:
    mov %rbx, %rdx
.Lj_loop_\TAG:
    mov %rbx, %rsi
.Lk_loop_\TAG:
    movsd (%rdi), %xmm0                /* center */
    movsd (%rdi,%r12,1), %xmm1         /* i+1 */
    addsd (%rdi,%r14,1), %xmm1         /* + i-1 */
    movsd (%rdi,%r13,1), %xmm2         /* j+1 */
    addsd (%rdi,%r15,1), %xmm2         /* + j-1 */
    movsd 8(%rdi), %xmm3               /* k+1 */
    addsd -8(%rdi), %xmm3              /* + k-1 */

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1                 /* xmm1 = sum of 6 neighbours */

    mulsd %xmm8, %xmm1                 /* 0.125 * sum */
    mulsd %xmm9, %xmm0                 /* 0.25 * center */
    addsd %xmm0, %xmm1                 /* result */

    movsd %xmm1, (%rax)

    add $8, %rdi
    add $8, %rax
    dec %rsi
    jnz .Lk_loop_\TAG

    add $16, %rdi
    add $16, %rax
    dec %rdx
    jnz .Lj_loop_\TAG

    lea (%rdi,%r13,2), %rdi
    lea (%rax,%r13,2), %rax
    dec %rcx
    jnz .Li_loop_\TAG
.endm

    .text
    .globl heat3d
    .type heat3d,@function
heat3d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r11      /* tsteps */
    mov %rsi, %r8       /* n */
    mov %rdx, %r9       /* A */
    mov %rcx, %r10      /* B */

    mov %r8, %rax
    imul %r8, %rax      /* rax = n*n */
    mov %rax, %r12
    shl $3, %r12        /* r12 = nn8 = n*n*8 */

    mov %r8, %r13
    shl $3, %r13        /* r13 = n8 = n*8 */

    mov %r12, %r14
    neg %r14             /* r14 = -nn8 */

    mov %r13, %r15
    neg %r15             /* r15 = -n8 */

    lea -2(%r8), %rbx    /* rbx = cnt = n-2 */

    movsd const0125(%rip), %xmm8
    movsd const025(%rip), %xmm9

t_loop:
    SWEEP %r9, %r10, ab     /* A -> B */
    SWEEP %r10, %r9, ba     /* B -> A */
    dec %r11
    jnz t_loop

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
const0125:
    .double 0.125
const025:
    .double 0.25
