# spmv : y = A * x   (matrix A in CSR)
# x86-64, System V ABI, GNU assembler (AT&T), SSE2 only (runs on any x86-64 CPU).
#
#   y[i] = sum_{k=rowptr[i] .. rowptr[i+1]-1} val[k] * x[col[k]]
#
# The elements of a row are always accumulated in increasing k, so the arithmetic
# is identical to a straightforward scalar reference.  To keep the long
# dependency chain of one row from limiting performance, two rows are processed
# in lock step (independent accumulators per row), which keeps each single row's
# reduction *exactly* in the original order.
#
# Arguments:
#   rdi = nrows            (rcx is not needed after pointer setup)
#   rsi = ncols            (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y

    .text
    .p2align 4
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %rsi           # y
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # register use from here on:
    #   rdx = &rowptr[i]        rdi = rows remaining      rsi = &y[i]
    #   rcx = col base          r8 = val base             r9  = x base
    #   rbx/r12 = cp0/vp0 (row i)      r13 = cnt0
    #   r14/r15 = cp1/vp1 (row i+1)    rbp = cnt1
    #   xmm8 = s0               xmm9 = s1                 r11 = dual counter

.Lspmv_pair:
    cmpq    $2, %rdi
    jl      .Lspmv_left

    movq    (%rdx),   %rax          # kstart0 = rowptr[i]
    movq    8(%rdx),  %r10          # kend0 = kstart1 = rowptr[i+1]
    movq    16(%rdx), %rbp          # kend1 = rowptr[i+2]
    leaq    (%rcx,%rax,8), %rbx     # cp0 = &col[kstart0]
    leaq    (%r8,%rax,8), %r12      # vp0 = &val[kstart0]
    leaq    (%rcx,%r10,8), %r14     # cp1 = &col[kstart1]
    leaq    (%r8,%r10,8), %r15      # vp1 = &val[kstart1]
    movq    %r10, %r13
    subq    %rax, %r13              # cnt0
    subq    %r10, %rbp              # cnt1
    addq    $16, %rdx
    subq    $2, %rdi

    xorps   %xmm8, %xmm8            # s0 = 0.0
    xorps   %xmm9, %xmm9            # s1 = 0.0

    # m = min(cnt0,cnt1): both rows have at least m elements, they are
    # accumulated together; the rest of the longer row is done afterwards.
    movq    %r13, %rax
    cmpq    %rbp, %rax
    cmovg   %rbp, %rax              # rax = min(cnt0,cnt1)
    testq   %rax, %rax
    jns     .Lspmv_mok
    xorl    %eax, %eax              # clamp (only for malformed CSR)
.Lspmv_mok:
    subq    %rax, %r13              # cnt0 -= m
    subq    %rax, %rbp              # cnt1 -= m
    testq   %rax, %rax
    jle     .Lspmv_nodual
    movq    %rax, %r11

.Lspmv_dual:                        # accumulates the first m entries of both rows
    movq    (%rbx), %rax
    movsd   (%r12), %xmm2
    mulsd   (%r9,%rax,8), %xmm2
    addsd   %xmm2, %xmm8
    movq    (%r14), %rax
    movsd   (%r15), %xmm2
    mulsd   (%r9,%rax,8), %xmm2
    addsd   %xmm2, %xmm9
    addq    $8, %rbx
    addq    $8, %r12
    addq    $8, %r14
    addq    $8, %r15
    decq    %r11
    jne     .Lspmv_dual

.Lspmv_nodual:
    testq   %r13, %r13
    jle     .Lspmv_row1
.Lspmv_row0:                        # remaining entries of row i
    movq    (%rbx), %r10
    movsd   (%r12), %xmm2
    mulsd   (%r9,%r10,8), %xmm2
    addsd   %xmm2, %xmm8
    addq    $8, %rbx
    addq    $8, %r12
    decq    %r13
    jne     .Lspmv_row0

.Lspmv_row1:                        # remaining entries of row i+1
    testq   %rbp, %rbp
    jle     .Lspmv_store
.Lspmv_row1_loop:
    movq    (%r14), %r10
    movsd   (%r15), %xmm2
    mulsd   (%r9,%r10,8), %xmm2
    addsd   %xmm2, %xmm9
    addq    $8, %r14
    addq    $8, %r15
    decq    %rbp
    jne     .Lspmv_row1_loop

.Lspmv_store:
    movsd   %xmm8, (%rsi)
    movsd   %xmm9, 8(%rsi)
    addq    $16, %rsi
    jmp     .Lspmv_pair

    # ---- a single row is left --------------------------------------------
.Lspmv_left:
    testq   %rdi, %rdi
    jle     .Lspmv_done
    movq    (%rdx),  %rax           # kstart
    movq    8(%rdx), %r13           # kend
    leaq    (%rcx,%rax,8), %rbx     # cp
    leaq    (%r8,%rax,8), %r12      # vp
    subq    %rax, %r13              # cnt
    xorps   %xmm8, %xmm8            # s = 0.0
    testq   %r13, %r13
    jle     .Lspmv_last_store
.Lspmv_last:
    movq    (%rbx), %r10
    movsd   (%r12), %xmm2
    mulsd   (%r9,%r10,8), %xmm2
    addsd   %xmm2, %xmm8
    addq    $8, %rbx
    addq    $8, %r12
    decq    %r13
    jne     .Lspmv_last
.Lspmv_last_store:
    movsd   %xmm8, (%rsi)

.Lspmv_done:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
