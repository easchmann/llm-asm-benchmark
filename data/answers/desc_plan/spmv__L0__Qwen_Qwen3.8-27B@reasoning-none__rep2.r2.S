    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Map arguments to registers
    # rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col
    # r8 = val, r9 = x, [rsp+40] = y
    movq    %rdi, %r12      # r12 = nrows
    movq    %rdx, %rbx      # rbx = rowptr
    movq    %rcx, %r13      # r13 = col
    movq    %r8,  %r14      # r14 = val
    movq    %r9,  %r15      # r15 = x
    movq    40(%rsp), %r10  # r10 = y

    movq    $0, %r11        # r11 = i (row index)

.outer_loop:
    cmpq    %r11, %r12
    jge     .done

    # Load start and end indices for row i
    # rowptr + 8*i
    leaq    (%rbx, %r11, 8), %rcx
    movq    (%rcx), %rdx        # rdx = start_idx
    movq    8(%rcx), %r8        # r8 = end_idx

    # Check if row is empty
    cmpq    %rdx, %r8
    je      .store_zero

    # count = end - start
    subq    %rdx, %r8           # r8 = count

    # Initialize accumulators to 0.0
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    %rdx, %rcx          # rcx = k

.inner_loop:
    cmpq    $4, %r8
    jl      .inner_tail

    # Process k+0
    movq    0*8(%r13, %rcx, 8), %rax       # rax = col[k]
    movsd   0*8(%r14, %rcx, 8), %xmm4      # xmm4 = val[k]
    movsd   (%r15, %rax, 8), %xmm5          # xmm5 = x[col[k]]
    mulsd   %xmm5, %xmm4                    # xmm4 = val * x
    addsd   %xmm4, %xmm0                    # s0 += ...

    # Process k+1
    movq    1*8(%r13, %rcx, 8), %rax       # rax = col[k+1]
    movsd   1*8(%r14, %rcx, 8), %xmm4      # xmm4 = val[k+1]
    movsd   (%r15, %rax, 8), %xmm5          # xmm5 = x[col[k+1]]
    mulsd   %xmm5, %xmm4                    # xmm4 = val * x
    addsd   %xmm4, %xmm1                    # s1 += ...

    # Process k+2
    movq    2*8(%r13, %rcx, 8), %rax       # rax = col[k+2]
    movsd   2*8(%r14, %rcx, 8), %xmm4      # xmm4 = val[k+2]
    movsd   (%r15, %rax, 8), %xmm5          # xmm5 = x[col[k+2]]
    mulsd   %xmm5, %xmm4                    # xmm4 = val * x
    addsd   %xmm4, %xmm2                    # s2 += ...

    # Process k+3
    movq    3*8(%r13, %rcx, 8), %rax       # rax = col[k+3]
    movsd   3*8(%r14, %rcx, 8), %xmm4      # xmm4 = val[k+3]
    movsd   (%r15, %rax, 8), %xmm5          # xmm5 = x[col[k+3]]
    mulsd   %xmm5, %xmm4                    # xmm4 = val * x
    addsd   %xmm4, %xmm3                    # s3 += ...

    addq    $4, %rcx                        # k += 4
    subq    $4, %r8                         # count -= 4
    jmp     .inner_loop

.inner_tail:
    testq   %r8, %r8
    je      .inner_end
    movq    (%r13, %rcx, 8), %rax
    movsd   (%r14, %rcx, 8), %xmm4
    movsd   (%r15, %rax, 8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0
    addq    $1, %rcx
    subq    $1, %r8
    jmp     .inner_tail

.inner_end:
    # Sum s0 + s1 + s2 + s3
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0

    # Store to y[i]
    movsd   %xmm0, (%r10, %r11, 8)

    jmp     .next_row

.store_zero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r10, %r11, 8)

.next_row:
    addq    $1, %r11
    jmp     .outer_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
