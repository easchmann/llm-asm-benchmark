        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        .cfi_startproc

        pushq   %rbp
        .cfi_def_cfa_offset 16
        .cfi_offset %rbp, -16
        pushq   %rbx
        .cfi_def_cfa_offset 24
        .cfi_offset %rbx, -24
        pushq   %r12
        .cfi_def_cfa_offset 32
        .cfi_offset %r12, -32
        pushq   %r13
        .cfi_def_cfa_offset 40
        .cfi_offset %r13, -40
        pushq   %r14
        .cfi_def_cfa_offset 48
        .cfi_offset %r14, -48
        pushq   %r15
        .cfi_def_cfa_offset 56
        .cfi_offset %r15, -56

        movq    %rdx, %r13          /* rowptr */
        movq    %rcx, %r14          /* col */
        movq    %r8,  %r15          /* val */
        movq    %r9,  %rbp          /* x */
        movq    %rdi, %rbx          /* nrows */
        movq    56(%rsp), %r12      /* y */

        testq   %rbx, %rbx
        jle     .Lrestore

        xorl    %r11d, %r11d        /* i = 0 */

.Lrow:
        movq    0(%r13,%r11,8), %rdx    /* k = rowptr[i]   */
        movq    8(%r13,%r11,8), %rcx    /* e = rowptr[i+1] */

        xorps   %xmm0, %xmm0            /* acc0 */
        xorps   %xmm1, %xmm1            /* acc1 */
        xorps   %xmm2, %xmm2            /* acc2 */
        xorps   %xmm3, %xmm3            /* acc3 */

        movq    %rcx, %rax
        subq    %rdx, %rax              /* count = e - k */
        cmpq    $8, %rax
        jb      .Ltail

        /* 4-way unrolled main loop */
        movq    %rax, %rsi
        shrq    $2, %rsi                /* n_iter = count / 4 */
        shlq    $2, %rsi
        addq    %rdx, %rsi              /* k_end_main = k + 4*n_iter */

.Lloop4:
        movq    (%r14,%rdx,8), %r8
        movsd   (%r15,%rdx,8), %xmm4
        movsd   (%rbp,%r8,8), %xmm5
        mulsd   %xmm5, %xmm4
        addsd   %xmm4, %xmm0
        addq    $1, %rdx

        movq    (%r14,%rdx,8), %r8
        movsd   (%r15,%rdx,8), %xmm4
        movsd   (%rbp,%r8,8), %xmm5
        mulsd   %xmm5, %xmm4
        addsd   %xmm4, %xmm1
        addq    $1, %rdx

        movq    (%r14,%rdx,8), %r8
        movsd   (%r15,%rdx,8), %xmm4
        movsd   (%rbp,%r8,8), %xmm5
        mulsd   %xmm5, %xmm4
        addsd   %xmm4, %xmm2
        addq    $1, %rdx

        movq    (%r14,%rdx,8), %r8
        movsd   (%r15,%rdx,8), %xmm4
        movsd   (%rbp,%r8,8), %xmm5
        mulsd   %xmm5, %xmm4
        addsd   %xmm4, %xmm3
        addq    $1, %rdx

        cmpq    %rsi, %rdx
        jb      .Lloop4

.Ltail:
        cmpq    %rcx, %rdx
        jae     .Lreduce
.Ltail_loop:
        movq    (%r14,%rdx,8), %r8
        movsd   (%r15,%rdx,8), %xmm4
        movsd   (%rbp,%r8,8), %xmm5
        mulsd   %xmm5, %xmm4
        addsd   %xmm4, %xmm0
        addq    $1, %rdx
        cmpq    %rcx, %rdx
        jb      .Ltail_loop

.Lreduce:
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        movsd   %xmm0, (%r12,%r11,8)

        addq    $1, %r11
        cmpq    %r11, %rbx
        ja      .Lrow

.Lrestore:
        popq    %r15
        .cfi_def_cfa_offset 48
        .cfi_restore %r15
        popq    %r14
        .cfi_def_cfa_offset 40
        .cfi_restore %r14
        popq    %r13
        .cfi_def_cfa_offset 32
        .cfi_restore %r13
        popq    %r12
        .cfi_def_cfa_offset 24
        .cfi_restore %r12
        popq    %rbx
        .cfi_def_cfa_offset 16
        .cfi_restore %rbx
        popq    %rbp
        .cfi_def_cfa_offset 8
        .cfi_restore %rbp
        ret

        .cfi_endproc
        .size   spmv, .-spmv
