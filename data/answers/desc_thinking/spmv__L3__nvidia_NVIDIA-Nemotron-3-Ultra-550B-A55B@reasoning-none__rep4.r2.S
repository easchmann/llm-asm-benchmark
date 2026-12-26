.text
.globl spmv
.type spmv, @function
spmv:
    # Arguments (System V AMD64 ABI):
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
    # r8  = val,    r9  = x
    # [rsp+8] = y (7th argument on stack)

    # Save callee-saved registers: rbx, rbp, r12, r13, r14, r15 (6 registers)
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Stack is now 16-byte aligned (6*8=48 bytes pushed, 48 % 16 = 0).
    # Return address is at 48(%rsp). 7th argument (y) is at 56(%rsp).

    movq    %rdi, %rbp        # nrows
    movq    56(%rsp), %rdi    # y (7th argument)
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
    popq    %rbp
    popq    %rbx
    ret
.size spmv, .-spmv
