/* call-id: 169244 */

    .text
    .globl heat3d
    .type heat3d, @function

/* Macro to perform one interior update step: dst = src + 0.125*(D_i+...). */
.macro UPDATE src, dst
    movq \src, %rdi          /* source base      */
    movq \dst, %rsi          /* destination base */

    /* m = n - 2 */
    movq %r13, %r8
    subq $2, %r8
    jle .Ldone_\@            /* if n <= 2, nothing to do */

    /* i loop */
    movq $1, %r9
.Li_\@:
    cmpq %r9, %r8
    jl  .Ldone_\@

    /* j loop */
    movq $1, %r10
.Lj_\@:
    cmpq %r10, %r8
    jl  .Ldone_j_\@

    /* compute base = (i*n + j)*n  (element index for (i,j,0)) */
    movq %r9, %rcx
    imulq %r13, %rcx         /* i*n           */
    addq %r10, %rcx          /* i*n + j       */
    imulq %r13, %rcx         /* (i*n + j)*n   */
    movq %rcx, %rax          /* base in %rax  */

    /* k loop */
    movq $1, %r11
.Lk_\@:
    cmpq %r11, %r8
    jl  .Ldone_k_\@

    /* index = base + k */
    movq %rax, %rcx
    addq %r11, %rcx          /* %rcx = index */

    /* center */
    movsd (%rdi,%rcx,8), %xmm0

    /* i+1 : index + n*n */
    movq %rcx, %rdx
    addq %rbx, %rdx          /* %rbx = n*n   */
    movsd (%rdi,%rdx,8), %xmm1

    /* i-1 : index - n*n */
    movq %rcx, %rdx
    subq %rbx, %rdx
    movsd (%rdi,%rdx,8), %xmm2

    /* j+1 : index + n */
    movq %rcx, %rdx
    addq %r13, %rdx
    movsd (%rdi,%rdx,8), %xmm3

    /* j-1 : index - n */
    movq %rcx, %rdx
    subq %r13, %rdx
    movsd (%rdi,%rdx,8), %xmm4

    /* k+1 : index + 1 */
    movq %rcx, %rdx
    incq %rdx
    movsd (%rdi,%rdx,8), %xmm5

    /* k-1 : index - 1 */
    movq %rcx, %rdx
    decq %rdx
    movsd (%rdi,%rdx,8), %xmm6

    /* sum = xmm1+xmm2+xmm3+xmm4+xmm5+xmm6 */
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1

    /* dst = 0.25*center + 0.125*sum */
    mulsd %xmm8, %xmm0       /* 0.25 * center   */
    mulsd %xmm9, %xmm1       /* 0.125 * sum     */
    addsd %xmm1, %xmm0

    /* store */
    movsd %xmm0, (%rsi,%rcx,8)

    incq %r11
    jmp  .Lk_\@
.Ldone_k_\@:

    incq %r10
    jmp  .Lj_\@
.Ldone_j_\@:

    incq %r9
    jmp  .Li_\@
.Ldone_\@:
.endm

/* void heat3d(long tsteps, long n, double *A, double *B) */
heat3d:
    /* save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* store tsteps on stack so we can use %r12 as step counter */
    subq $8, %rsp
    movq %rdi, (%rsp)

    /* move arguments to callee-saved registers */
    movq %rsi, %r13          /* n   */
    movq %rdx, %r14          /* A   */
    movq %rcx, %r15          /* B   */

    /* compute n*n and n*8 */
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %rbx          /* %rbx = n*n     */
    movq %r13, %rax
    shlq $3, %rax
    movq %rax, %rbp          /* %rbp = 8*n     */

    /* load constants into xmm registers */
    movsd .Lconst025(%rip), %xmm8
    movsd .Lconst0125(%rip), %xmm9

    /* step counter */
    movq $0, %r12            /* step = 0 */

.Lstep_loop:
    movq (%rsp), %rcx        /* load tsteps */
    cmpq %r12, %rcx
    jle .Ldone_steps

    /* one complete step: A -> B, then B -> A */
    UPDATE %r14, %r15
    UPDATE %r15, %r14

    incq %r12
    jmp .Lstep_loop

.Ldone_steps:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.Lconst025:
    .double 0.25
.Lconst0125:
    .double 0.125
.size heat3d, .-heat3d
