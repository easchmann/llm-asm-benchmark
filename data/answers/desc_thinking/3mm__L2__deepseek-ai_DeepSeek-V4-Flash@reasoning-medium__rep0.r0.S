.text
.globl mm3
.type mm3, @function

.macro MATMUL_SCALAR
    /* rdi = m, rsi = n, rdx = k, rcx = A, r8 = B, r9 = C */
    movq %rdi, %rax              /* row counter */

.Lmat_i\@:
    testq %rax, %rax
    jz   .Lmat_done\@

    xorl %r10d, %r10d            /* j = 0 */

.Lmat_j\@:
    cmpq %rsi, %r10
    jge  .Lmat_nextrow\@

    xorpd %xmm0, %xmm0           /* sum = 0 */
    leaq (%r8,%r10,8), %r11      /* Bptr = B + j */
    xorl %edi, %edi              /* p = 0 */

.Lmat_p\@:
    cmpq %rdx, %rdi
    jge  .Lmat_store\@

    movsd (%rcx,%rdi,8), %xmm1   /* A[i*k + p] */
    mulsd (%r11), %xmm1          /* * B[p*n + j] */
    addsd %xmm1, %xmm0

    leaq (%r11,%rsi,8), %r11     /* Bptr -> next row, same j */
    incq %rdi
    jmp  .Lmat_p\@

.Lmat_store\@:
    movsd %xmm0, (%r9,%r10,8)    /* C[i*n + j] = sum */
    incq %r10
    jmp  .Lmat_j\@

.Lmat_nextrow\@:
    leaq (%rcx,%rdx,8), %rcx     /* A -> next row */
    leaq (%r9,%rsi,8), %r9       /* C -> next row */
    decq %rax
    jmp  .Lmat_i\@

.Lmat_done\@:
.endm

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    subq $64, %rsp
    movq %rsp, %rbp

    /* Save dimensions and pointers. */
    movq %rdi, %r12              /* ni */
    movq %rsi, %r13              /* nj */
    movq %rdx, %r14              /* nk */
    movq %rcx, %r15              /* nl */
    movq %r8, %rbx               /* nm */
    movq %r9, 0(%rbp)            /* E */

    /* Stack arguments: A, B, F, C, D, G */
    movq 120(%rbp), %rax
    movq %rax, 8(%rbp)           /* A */
    movq 128(%rbp), %rax
    movq %rax, 16(%rbp)          /* B */
    movq 136(%rbp), %rax
    movq %rax, 24(%rbp)          /* F */
    movq 144(%rbp), %rax
    movq %rax, 32(%rbp)          /* C */
    movq 152(%rbp), %rax
    movq %rax, 40(%rbp)          /* D */
    movq 160(%rbp), %rax
    movq %rax, 48(%rbp)          /* G */

    /* E = A * B */
    movq %r12, %rdi              /* ni */
    movq %r13, %rsi              /* nj */
    movq %r14, %rdx              /* nk */
    movq 8(%rbp), %rcx           /* A */
    movq 16(%rbp), %r8           /* B */
    movq 0(%rbp), %r9            /* E */
    MATMUL_SCALAR

    /* F = C * D */
    movq %r13, %rdi              /* nj */
    movq %r15, %rsi              /* nl */
    movq %rbx, %rdx              /* nm */
    movq 32(%rbp), %rcx          /* C */
    movq 40(%rbp), %r8           /* D */
    movq 24(%rbp), %r9           /* F */
    MATMUL_SCALAR

    /* G = E * F */
    movq %r12, %rdi              /* ni */
    movq %r15, %rsi              /* nl */
    movq %r13, %rdx              /* nj */
    movq 0(%rbp), %rcx           /* E */
    movq 24(%rbp), %r8           /* F */
    movq 48(%rbp), %r9           /* G */
    MATMUL_SCALAR

    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    retq

.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
