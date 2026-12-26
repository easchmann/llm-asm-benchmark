        .text
        .p2align 4
        .globl  spmv
        .type   spmv,@function
spmv:
        /* REGISTERS
           edi = nrows (constant), esi = row index i
           rdx = rowptr, rcx = col, r8 = val, r9 = x
           rbp = y (7th argument, taken off the stack)
           r10 = nz index k, r11 = end index of row, rax = scratch */

        pushq   %rbp
        movq    16(%rsp), %rbp          /* y = 7th argument          */
        xorl    %esi, %esi              /* i = 0                     */

        .p2align 4
.Lrow:
        movq    (%rdx,%rsi,8), %r10     /* k   = rowptr[i]           */
        movq    8(%rdx,%rsi,8), %r11    /* end = rowptr[i+1]         */
        vxorpd  %ymm0, %ymm0, %ymm0     /* 4-way accumulator         */
        vxorpd  %xmm1, %xmm1, %xmm1     /* scalar tail accumulator   */

        /* is there a full block of 4 nonzeros? */
        movq    %r10, %rax
        addq    $4, %rax
        cmpq    %r11, %rax
        jg      .Ltail                  /* no -> scalar handling     */

        .p2align 4
.Lv4:                                   /* process 4 nonzeros        */
        movq    (%rcx,%r10,8), %rax     /* col[k]                    */
        vmovsd  (%r9,%rax,8), %xmm2     /* x0 = x[col[k]]            */
        movq    8(%rcx,%r10,8), %rax
        vmovhpd (%r9,%rax,8), %xmm2, %xmm2      /* [x0,x1]           */
        movq    16(%rcx,%r10,8), %rax
        vmovsd  (%r9,%rax,8), %xmm3
        movq    24(%rcx,%r10,8), %rax
        vmovhpd (%r9,%rax,8), %xmm3, %xmm3      /* [x2,x3]           */
        vinsertf128 $1, %xmm3, %ymm2, %ymm2     /* [x0,x1,x2,x3]     */
        vmovupd (%r8,%r10,8), %ymm4     /* 4 values                  */
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %r10
        leaq    4(%r10), %rax
        cmpq    %r11, %rax
        jle     .Lv4

        .p2align 4
.Ltail:                                 /* 0..3 remaining nonzeros   */
        cmpq    %r11, %r10
        jge     .Lstore                 /* also covers empty rows    */
        movq    (%rcx,%r10,8), %rax
        vmovsd  (%r9,%rax,8), %xmm2
        vmulsd  (%r8,%r10,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        incq    %r10
        jmp     .Ltail

        .p2align 4
.Lstore:                                /* horizontal reduce + store */
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbp,%rsi,8)    /* y[i]                      */

        incq    %rsi
        cmpq    %rdi, %rsi
        jl      .Lrow

        vzeroupper
        popq    %rbp
        ret

        .size   spmv,.-spmv
        .section .note.GNU-stack,"",@progbits
