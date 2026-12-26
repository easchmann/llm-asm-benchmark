.text
.globl spmv
.type spmv, @function
spmv:
    # Arguments (System V AMD64 ABI):
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
    # r8  = val,    r9  = x
    # [rsp+8] = y

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp        # nrows
    movq    8(%rsp), %rdi     # y (from stack, 6*8=48 bytes pushed + 8 return addr = 56, 56+8=64? Wait.
                              # push rbp, rbx, r12, r13, r14, r15 = 6 pushes = 48 bytes.
                              # Stack aligned to 16 before call. Call pushes 8. RSP % 16 = 8.
                              # 6 pushes = 48. 48 % 16 = 0. RSP % 16 = 8.
                              # Arg 7 (y) at 8(%rsp) relative to current RSP.
                              # Correct.
                              # )
    movq    %rdx, %r12        # rowptr
    movq    %rcx, %r13        # col
    movq    %r8,  %r14        # val
    movq    %r9,  %r15        # x

    xorq    %rsi, %rsi        # row index i = 0

.L_loop_rows:
    cmpq    %rbp, %rsi
    jge     .L_done

    # Load rowptr[i] and rowptr[i+1]
    movq    (%r12,%rsi,8), %rax       # rowptr[i]
    movq    8(%r12,%rsi,8), %rdx      # rowptr[i+1]
    subq    %rax, %rdx                # count = rowptr[i+1] - rowptr[i]
    jz      .L_empty_row

    # Pointers to col and val for this row
    leaq    (%r13,%rax,8), %rbx       # col + rowptr[i] * 8
    leaq    (%r14,%rax,8), %r8        # val + rowptr[i] * 8

    vxorpd  %xmm0, %xmm0, %xmm0       # sum = 0.0
    movq    %rdx, %rcx                # count

.L_scalar_body:
    testq   %rcx, %rcx
    jz      .L_store_result

    movq    (%rbx), %rax              # load col[idx]
    addq    $8, %rbx
    movsd   (%r15,%rax,8), %xmm1      # load x[col[idx]]
    mulsd   (%r8), %xmm1              # multiply by val[idx]
    addq    $8, %r8
    addsd   %xmm1, %xmm0              # accumulate
    decq    %rcx
    jmp     .L_scalar_body

.L_empty_row:
    vxorpd  %xmm0, %xmm0, %xmm0       # sum = 0.0

.L_store_result:
    movsd   %xmm0, (%rdi,%rsi,8)      # y[i] = sum

    incq    %rsi
    jmp     .L_loop_rows

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size spmv, .-spmv
