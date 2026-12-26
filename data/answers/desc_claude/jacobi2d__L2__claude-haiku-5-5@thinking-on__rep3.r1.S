/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * Performs 2*tsteps sweeps, alternating source and destination:
 *   sweep 1: B <- stencil(A), sweep 2: A <- stencil(B), and so on.
 * Only interior points 1..n-2 (both dimensions) are written.
 * Each point computes 0.2 * (c + left + right + down + up), with the
 * additions in the order given in the specification.
 *
 * Register use:
 *   r8  = current source matrix         r9  = current destination matrix
 *   r11 = source row i                  r12 = destination row i
 *   rdx = source row i-1                r10 = unused
 *   r13 = row stride in bytes (n*8)     r14 = n-2 (last interior index)
 *   rdi = (n-2)*8 (last interior byte offset)
 *   r15 = sweeps remaining              rbp = i
 *   rbx = byte offset of j              rax = scratch
 *   xmm7 = 0.2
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

    mov  %rdi, %r15             /* tsteps */
    add  %r15, %r15             /* sweeps = 2*tsteps */
    mov  %rsi, %r13             /* n */
    shl  $3, %r13               /* stride = n*8 bytes */
    lea  -2(%rsi), %r14         /* n-2 */
    lea  (,%r14,8), %rdi        /* (n-2)*8 */
    mov  %rdx, %r8              /* src = A */
    mov  %rcx, %r9              /* dst = B */

    movsd .LC0(%rip), %xmm7     /* 0.2 */

.Lsweep:
    test %r15, %r15
    jz   .Ldone

    mov  $1, %rbp               /* i = 1 */
.Lrow:
    cmp  %r14, %rbp
    jg   .Lrow_done

    mov  %rbp, %rax
    imul %r13, %rax             /* i*stride */
    lea  (%r8,%rax), %r11       /* src row i */
    lea  (%r9,%rax), %r12       /* dst row i */
    mov  %r11, %rdx
    sub  %r13, %rdx             /* src row i-1 */

    mov  $8, %rbx               /* byte offset of j = 1 */
.Lcol:
    cmp  %rdi, %rbx
    ja   .Lrow_next

    movsd  (%r11,%rbx), %xmm0           /* A[i][j] */
    addsd  -8(%r11,%rbx), %xmm0         /* + A[i][j-1] */
    addsd  8(%r11,%rbx), %xmm0          /* + A[i][j+1] */
    addsd  (%r11,%r13), %xmm0           /* + A[i+1][j] */
    addsd  (%rdx,%rbx), %xmm0           /* + A[i-1][j] */
    mulsd  %xmm7, %xmm0
    movsd  %xmm0, (%r12,%rbx)

    add  $8, %rbx
    jmp  .Lcol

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
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
