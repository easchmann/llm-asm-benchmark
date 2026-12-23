    .section .rodata
    .align 8
.LC_quarter:
    .double 0.25
.LC_eighth:
    .double 0.125

    .text
    .globl heat3d

/* One stencil pass: DST = 0.25*SRC + 0.125*sum(six neighbours) */
.macro STENCIL_PASS src, dst
    /* i loop: rdi = i, 1 .. n-2 */
    movq $1, %rdi
    movq %r14, %rdx          /* i offset = 1 * n^2 * 8 */
.Li_loop\@:
    cmpq %r9, %rdi
    jg .Lend_i\@

    /* j loop: rsi = j, 1 .. n-2 */
    movq $1, %rsi
    movq %r13, %rax          /* j offset = 1 * n * 8 */
.Lj_loop\@:
    cmpq %r9, %rsi
    jg .Lend_j\@

    /* base_byte = i_offset + j_offset */
    movq %rdx, %rbp
    addq %rax, %rbp

    /* k loop: rcx = k, 1 .. n-2 */
    movq $1, %rcx
.Lk_loop\@:
    cmpq %r9, %rcx
    jg .Lend_k\@

    /* byte offset of current element */
    leaq (%rbp,%rcx,8), %r8

    /* load current value */
    movsd (\src,%r8), %xmm0

    /* k +/- 1 */
    movsd -8(\src,%r8), %xmm1
    movsd 8(\src,%r8), %xmm2

    /* i+1 plane */
    movq %r8, %r12
    addq %r14, %r12
    movsd (\src,%r12), %xmm3

    /* i-1 plane */
    movq %r8, %r12
    subq %r14, %r12
    movsd (\src,%r12), %xmm4

    /* j+1 plane */
    movq %r8, %r12
    addq %r13, %r12
    movsd (\src,%r12), %xmm5

    /* j-1 plane */
    movq %r8, %r12
    subq %r13, %r12
    movsd (\src,%r12), %xmm6

    /* sum six neighbours */
    movsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7

    /* scale */
    mulsd .LC_eighth(%rip), %xmm7
    mulsd .LC_quarter(%rip), %xmm0
    addsd %xmm7, %xmm0

    /* store to destination */
    movsd %xmm0, (\dst,%r8)

    incq %rcx
    jmp .Lk_loop\@
.Lend_k\@:

    addq %r13, %rax
    incq %rsi
    jmp .Lj_loop\@
.Lend_j\@:

    addq %r14, %rdx
    incq %rdi
    jmp .Li_loop\@
.Lend_i\@:
.endm

heat3d:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments */
    movq %rdi, %r15          /* tsteps */
    movq %rsi, %r8           /* n */
    movq %rdx, %r10          /* A */
    movq %rcx, %r11          /* B */

    /* Precompute byte offsets and loop bound */
    movq %r8, %rax
    imulq %r8, %rax          /* rax = n*n */
    movq %r8, %r13
    shlq $3, %r13            /* r13 = n*8 */
    shlq $3, %rax
    movq %rax, %r14          /* r14 = n*n*8 */
    movq %r8, %rax
    subq $2, %rax
    movq %rax, %r9           /* r9 = n-2 */

    xorl %ebx, %ebx          /* step counter */

.Lstep_loop:
    cmpq %r15, %rbx
    jge .Ldone

    /* Pass 1: B = stencil(A) */
    STENCIL_PASS %r10, %r11

    /* Pass 2: A = stencil(B) */
    STENCIL_PASS %r11, %r10

    incq %rbx
    jmp .Lstep_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
