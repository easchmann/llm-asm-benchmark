        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        # Arguments (System V):
        #   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
        #   r8  = val,   r9  = x,     8(%rsp) = y
        movq    8(%rsp), %r10           # r10 = y

.Lrow_loop:
        movq    (%rdx), %rax            # k   = rowptr[i]
        movq    8(%rdx), %rsi           # end = rowptr[i + 1]
        vxorpd  %xmm0, %xmm0, %xmm0     # s = 0.0

        cmpq    %rsi, %rax
        jge     .Lstore                 # empty row -> store 0.0

        .p2align 4
.Lk_loop:
        movq    (%rcx,%rax,8), %r11     # c   = col[k]
        vmovsd  (%r9,%r11,8), %xmm1     # t   = x[col[k]]
        vmulsd  (%r8,%rax,8), %xmm1, %xmm1  # t = val[k] * t
        vaddsd  %xmm1, %xmm0, %xmm0     # s += t
        addq    $1, %rax                # k++
        cmpq    %rsi, %rax
        jl      .Lk_loop

.Lstore:
        vmovsd  %xmm0, (%r10)           # y[i] = s

        addq    $8, %rdx                # next rowptr entry
        addq    $8, %r10                # next y entry
        subq    $1, %rdi                # one row left
        jg      .Lrow_loop

        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack, "", @progbits
