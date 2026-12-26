# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# SysV: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, 8(%rsp)=y

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r10           # y
        movq    (%rdx), %r11            # k = rowptr[0]
        testq   %rdi, %rdi
        jle     .Ldone
        .p2align 4
.Lrow:
        movq    8(%rdx), %rsi           # end = rowptr[i+1]
        vxorpd  %xmm0, %xmm0, %xmm0     # s = 0.0
        cmpq    %rsi, %r11
        jge     .Lstore

        # unroll by 2 while preserving sequential summation order
        leaq    1(%r11), %rax
        cmpq    %rsi, %rax
        jge     .Ltail
        .p2align 4
.Lk2:
        movq    (%rcx,%r11,8), %rax
        vmovsd  (%r8,%r11,8), %xmm1
        vmulsd  (%r9,%rax,8), %xmm1, %xmm1
        movq    8(%rcx,%r11,8), %rax
        vmovsd  8(%r8,%r11,8), %xmm2
        vmulsd  (%r9,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $2, %r11
        leaq    1(%r11), %rax
        cmpq    %rsi, %rax
        jl      .Lk2
.Ltail:
        cmpq    %rsi, %r11
        jge     .Lstore
        movq    (%rcx,%r11,8), %rax
        vmovsd  (%r8,%r11,8), %xmm1
        vmulsd  (%r9,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
.Lstore:
        vmovsd  %xmm0, (%r10)
        movq    %rsi, %r11              # k = rowptr[i+1]
        addq    $8, %r10
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lrow
.Ldone:
        vzeroupper
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
