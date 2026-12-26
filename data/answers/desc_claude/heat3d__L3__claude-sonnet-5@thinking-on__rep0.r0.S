/* heat3d: x86-64 SysV implementation using SSE2 scalar double arithmetic.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * A, B are n x n x n arrays, index (i,j,k) at offset (i*n+j)*n+k.
 * Each tstep: compute interior of B from A, then interior of A from B.
 */

.globl heat3d

.section .rodata
.align 8
.Lsix:
    .double 6.0
.Lc125:
    .double 0.125

.text

/* STENCIL_PASS SRC, DST
 *
 * Register usage inside the macro:
 *   r14 = n                     (persistent, not modified)
 *   r8  = +n*n*8  (stride for i +1)
 *   r9  = -n*n*8  (stride for i -1)
 *   r10 = +n*8    (stride for j +1)
 *   r11 = -n*8    (stride for j -1)
 *   rbp = DST - SRC  (constant pointer offset between the two arrays)
 *   rax = pointer to SRC(i,1,1)      (updated each i iteration)
 *   rbx = i remaining count
 *   rcx = pointer to SRC(i,j,1)      (updated each j iteration)
 *   rdx = j remaining count
 *   rsi = pointer to SRC(i,j,k)  ("p", updated each k iteration)
 *   rdi = k remaining count
 *   xmm6 = 6.0 (constant, set up by caller)
 *   xmm7 = 0.125 (constant, set up by caller)
 */
.macro STENCIL_PASS SRC, DST
    mov     %r14, %r8
    imul    %r14, %r8
    shl     $3, %r8
    mov     %r8, %r9
    neg     %r9

    lea     0(,%r14,8), %r10
    mov     %r10, %r11
    neg     %r11

    mov     \DST, %rbp
    sub     \SRC, %rbp

    mov     \SRC, %rax
    add     %r8, %rax
    add     %r10, %rax
    add     $8, %rax

    lea     -2(%r14), %rbx

1:
    test    %rbx, %rbx
    jz      2f

    mov     %rax, %rcx
    lea     -2(%r14), %rdx

3:
    test    %rdx, %rdx
    jz      4f

    mov     %rcx, %rsi
    lea     -2(%r14), %rdi

5:
    test    %rdi, %rdi
    jz      6f

    movsd   (%rsi), %xmm0
    movsd   -8(%rsi), %xmm1
    addsd   8(%rsi), %xmm1
    movsd   (%rsi,%r10,1), %xmm2
    addsd   (%rsi,%r11,1), %xmm2
    movsd   (%rsi,%r8,1), %xmm3
    addsd   (%rsi,%r9,1), %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1

    movsd   %xmm0, %xmm4
    mulsd   %xmm6, %xmm4
    subsd   %xmm4, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0

    movsd   %xmm0, (%rsi,%rbp,1)

    add     $8, %rsi
    dec     %rdi
    jmp     5b
6:
    add     %r10, %rcx
    dec     %rdx
    jmp     3b
4:
    add     %r8, %rax
    dec     %rbx
    jmp     1b
2:
.endm

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15      /* tsteps */
    mov     %rsi, %r14      /* n */
    mov     %rdx, %r12      /* A */
    mov     %rcx, %r13      /* B */

    movsd   .Lsix(%rip), %xmm6
    movsd   .Lc125(%rip), %xmm7

    test    %r15, %r15
    jz      .Ldone

.Ltstep:
    STENCIL_PASS %r12, %r13   /* B = f(A) */
    STENCIL_PASS %r13, %r12   /* A = f(B) */
    dec     %r15
    jnz     .Ltstep

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
