        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Save arguments and precompute strides and vector bounds. */
        movq    %rdi, %r12              /* r12 = n */
        movq    %rsi, %r13              /* r13 = m */
        movq    %rdx, %r14              /* r14 = current C row */
        movq    %rcx, %r15              /* r15 = A */
        leaq    0(,%rsi,8), %rbp        /* rbp = 8*m, A row stride */
        leaq    0(,%rdi,8), %rdx        /* rdx = 8*n, C row stride */

        movq    %r13, %rsi
        andq    $-16, %rsi              /* m rounded down to 16 */
        movq    %r13, %rdi
        andq    $-4, %rdi               /* m rounded down to 4 */

        xorl    %ebx, %ebx              /* i = 0 */
        movq    %r15, %r8               /* base of A row i */

.Lrow_loop:
        movq    %r15, %r9               /* base of A row j, j = 0 */
        movq    %r14, %r10              /* address of C(i,0) */
        leaq    1(%rbx), %r11           /* i+1 outputs in this row */

.Lcolumn_loop:
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        xorl    %eax, %eax              /* k = 0 */

        /* Process sixteen elements per iteration. */
        cmpq    %rsi, %rax
        jge     .Lvector4_entry

.Lvector16_loop:
        vmovupd 0(%r8,%rax,8), %ymm6
        vmulpd  0(%r9,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2

        vmovupd 32(%r8,%rax,8), %ymm6
        vmulpd  32(%r9,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3

        vmovupd 64(%r8,%rax,8), %ymm6
        vmulpd  64(%r9,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4

        vmovupd 96(%r8,%rax,8), %ymm6
        vmulpd  96(%r9,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5

        addq    $16, %rax
        cmpq    %rsi, %rax
        jl      .Lvector16_loop

.Lvector4_entry:
        cmpq    %rdi, %rax
        jge     .Lreduce

        /* Process remaining complete groups of four elements. */
.Lvector4_loop:
        vmovupd (%r8,%rax,8), %ymm6
        vmulpd  (%r9,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        addq    $4, %rax
        cmpq    %rdi, %rax
        jl      .Lvector4_loop

.Lreduce:
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2

        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2     /* low double = partial dot product */

        /* Handle the zero-to-three-element scalar tail. */
        cmpq    %r13, %rax
        jge     .Lupdate_c

.Lscalar_loop:
        vmovsd  (%r8,%rax,8), %xmm6
        vmulsd  (%r9,%rax,8), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2
        incq    %rax
        cmpq    %r13, %rax
        jl      .Lscalar_loop

.Lupdate_c:
        vmulsd  %xmm0, %xmm2, %xmm6     /* alpha * dot product */
        vmovsd  (%r10), %xmm7
        vmulsd  %xmm1, %xmm7, %xmm7     /* beta * old C(i,j) */
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  %xmm6, (%r10)

        addq    %rbp, %r9               /* next A row j */
        addq    $8, %r10                /* next lower-triangle C element */
        decq    %r11
        jnz     .Lcolumn_loop

        incq    %rbx
        addq    %rbp, %r8               /* next A row i */
        addq    %rdx, %r14              /* next C row */
        cmpq    %r12, %rbx
        jl      .Lrow_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
