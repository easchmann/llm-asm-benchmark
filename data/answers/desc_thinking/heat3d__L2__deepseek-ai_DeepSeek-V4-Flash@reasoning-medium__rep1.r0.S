/* heat3d.S - x86-64 AT&T assembly implementation of heat3d */

.text
.globl heat3d

/* Macro to update destination array from source array.
   Arguments: FROM = source base register, TO = destination base register. */
.macro UPDATE FROM, TO
    movq    $1, %r8                 /* i = 1 */
.Lupdate_i_loop\@:
    cmpq    %r10, %r8               /* i < n-1 ? */
    jge     .Lupdate_i_end\@

    movq    $1, %r9                 /* j = 1 */
.Lupdate_j_loop\@:
    cmpq    %r10, %r9               /* j < n-1 ? */
    jge     .Lupdate_j_end\@

    /* compute offset (i*n + j)*n in bytes */
    movq    %r8, %rax               /* i */
    imulq   %r12, %rax              /* i*n */
    addq    %r9, %rax               /* i*n + j */
    imulq   %r12, %rax              /* (i*n + j)*n */
    shlq    $3, %rax                /* times 8 */

    /* set up pointers to k=0 */
    leaq    (\FROM,%rax), %rsi      /* source base + offset */
    leaq    (\TO,%rax), %rdi        /* dest base + offset */
    addq    $8, %rsi                /* move to k=1 */
    addq    $8, %rdi

    movq    $1, %rcx                /* k = 1 */
.Lupdate_k_loop\@:
    cmpq    %r10, %rcx              /* k < n-1 ? */
    jge     .Lupdate_k_end\@

    /* load neighbours */
    movsd   (%rsi), %xmm0           /* center */
    movsd   8(%rsi), %xmm1          /* k+1 */
    movsd   -8(%rsi), %xmm2         /* k-1 */
    movsd   (%rsi,%rbx), %xmm3      /* k+n (rbx = n*8) */
    movq    %rsi, %rax
    subq    %rbx, %rax
    movsd   (%rax), %xmm4           /* k-n */
    movsd   (%rsi,%rdx), %xmm5      /* k+n^2 (rdx = n^2*8) */
    movq    %rsi, %rax
    subq    %rdx, %rax
    movsd   (%rax), %xmm6           /* k-n^2 */

    /* D_i = xmm5 - 2*center + xmm6 */
    movapd  %xmm5, %xmm7
    subsd   %xmm0, %xmm7
    subsd   %xmm0, %xmm7
    addsd   %xmm6, %xmm7
    movapd  %xmm7, %xmm8            /* D_i */

    /* D_j = xmm3 - 2*center + xmm4 */
    movapd  %xmm3, %xmm7
    subsd   %xmm0, %xmm7
    subsd   %xmm0, %xmm7
    addsd   %xmm4, %xmm7
    movapd  %xmm7, %xmm9            /* D_j */

    /* D_k = xmm1 - 2*center + xmm2 */
    movapd  %xmm1, %xmm7
    subsd   %xmm0, %xmm7
    subsd   %xmm0, %xmm7
    addsd   %xmm2, %xmm7            /* D_k */

    /* total = D_i + D_j + D_k */
    addsd   %xmm8, %xmm7
    addsd   %xmm9, %xmm7            /* total */

    /* result = center + 0.125 * total */
    mulsd   %xmm10, %xmm7
    addsd   %xmm0, %xmm7
    movsd   %xmm7, (%rdi)

    /* advance pointers and k */
    addq    $8, %rsi
    addq    $8, %rdi
    incq    %rcx
    jmp     .Lupdate_k_loop\@
.Lupdate_k_end\@:

    incq    %r9
    jmp     .Lupdate_j_loop\@
.Lupdate_j_end\@:

    incq    %r8
    jmp     .Lupdate_i_loop\@
.Lupdate_i_end\@:
.endm

heat3d:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Parameters:
       rdi = tsteps, rsi = n, rdx = A, rcx = B */
    movq    %rsi, %r12              /* n */
    movq    %rdi, %r13              /* tsteps */
    movq    %rdx, %r14              /* A */
    movq    %rcx, %r15              /* B */

    /* rbp = n^2 */
    movq    %r12, %rax
    imulq   %r12, %rax
    movq    %rax, %rbp

    /* rbx = n*8 (byte stride for j) */
    leaq    (,%r12,8), %rbx

    /* rdx = n^2*8 (byte stride for i) */
    leaq    (,%rbp,8), %rdx

    /* r10 = n-1 (loop bound) */
    leaq    -1(%r12), %r10

    /* constant 0.125 */
    movsd   .Lcst, %xmm10

step_loop:
    testq   %r13, %r13
    jz      done

    /* B = A + 0.125*(D_i A + D_j A + D_k A) */
    UPDATE  %r14, %r15

    /* A = B + 0.125*(D_i B + D_j B + D_k B) */
    UPDATE  %r15, %r14

    decq    %r13
    jmp     step_loop

done:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.Lcst:
    .double 0.125
.section .text
