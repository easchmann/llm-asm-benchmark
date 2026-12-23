/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * Alternates sweeps B<-A and A<-B, 2*tsteps sweeps total. Each sweep is
 * vectorized over j with SSE2 (2 doubles per iteration, scalar tail).
 * Each lane evaluates the same operations in the same order as the scalar
 * formula, so results match a scalar implementation bit for bit.
 * Only interior elements are written; borders are never touched.
 *
 * Register use:
 *   r8  = current source matrix      r9  = current destination matrix
 *   r11 = source row i base          rdx = source row i-1 base
 *   r12 = destination row i base     r13 = row stride in bytes (n*8)
 *   r14 = n-2 (last interior index)  rdi = (n-2)*8 (last interior byte offset)
 *   r15 = sweeps remaining           rbp = i          rbx = byte offset of j
 *   xmm7 = {0.2, 0.2}
 */

    .text
    .globl jacobi2d
    .type  jacobi2d, @function

jacobi2d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdx, %r8              /* src = A */
    mov  %rcx, %r9              /* dst = B */
    mov  %rdi, %r15
    add  %r15, %r15             /* sweeps = 2*tsteps */
    lea  (,%rsi,8), %r13        /* stride = n*8 */
    lea  -2(%rsi), %r14         /* n-2 */
    lea  (,%r14,8), %rdi        /* (n-2)*8 */

    movsd .LC0(%rip), %xmm7
    unpcklpd %xmm7, %xmm7       /* broadcast 0.2 */

.Lsweep:
    test %r15, %r15
    jz   .Ldone

    mov  $1, %ebp               /* i = 1 */
.Lrow:
    cmp  %r14, %rbp
    jg   .Lrow_done

    mov  %rbp, %rax
    imul %r13, %rax             /* i*stride */
    lea  (%r8,%rax), %r11       /* src row i */
    mov  %r11, %rdx
    sub  %r13, %rdx             /* src row i-1 */
    lea  (%r9,%rax), %r12       /* dst row i */

    mov  $8, %ebx               /* j = 1 (byte offset) */

.Lpair:
    lea  8(%rbx), %rax
    cmp  %rdi, %rax             /* j+1 <= n-2 ? */
    ja   .Ltail

    movupd (%r11,%rbx), %xmm0           /* c = A[i][j..j+1] */
    movupd -8(%r11,%rbx), %xmm1         /* left */
    addpd  %xmm1, %xmm0
    movupd 8(%r11,%rbx), %xmm1          /* right */
    addpd  %xmm1, %xmm0
    movupd (%r11,%r13), %xmm1           /* down (row i+1) */
    addpd  %xmm1, %xmm0
    movupd (%rdx,%rbx), %xmm1           /* up (row i-1) */
    addpd  %xmm1, %xmm0
    mulpd  %xmm7, %xmm0
    movupd %xmm0, (%r12,%rbx)

    add  $16, %rbx
    jmp  .Lpair

.Ltail:
    cmp  %rdi, %rbx             /* one element left at j = n-2 ? */
    ja   .Lrow_next

    movsd (%r11,%rbx), %xmm0
    addsd -8(%r11,%rbx), %xmm0
    addsd 8(%r11,%rbx), %xmm0
    addsd (%r11,%r13), %xmm0
    addsd (%rdx,%rbx), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r12,%rbx)

.Lrow_next:
    inc  %rbp
    jmp  .Lrow

.Lrow_done:
    xchg %r8, %r9               /* swap roles for the next sweep */
    dec  %r15
    jmp  .Lsweep

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 16
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
