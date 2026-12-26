.globl spmv
.type spmv, @function
spmv:
.cfi_startproc
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    # Arguments:
    # rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col, r8 = val, r9 = x
    # 7th argument y is on stack at 16(%rsp) after push
    movq    16(%rsp), %r10          # r10 = y
    movq    %rdi, %r11              # r11 = rows left
    xorl    %esi, %esi              # rsi = row index i = 0

.loop_row:
    testq   %r11, %r11
    jz      .done
    decq    %r11

    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx, %rsi, 8), %rax   # rax = start = rowptr[i]
    movq    8(%rdx, %rsi, 8), %rbx  # rbx = end = rowptr[i+1]

    cmpq    %rax, %rbx
    je      .zero_row

    # Two scalar accumulators for ILP
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

.loop_vec:
    # First element
    cmpq    %rax, %rbx
    jge     .reduce
    movq    (%rcx, %rax, 8), %rdi       # col[k]
    vmovsd  (%r8, %rax, 8), %xmm2       # val[k]
    vmulsd  (%r9, %rdi, 8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax

    # Second element
    cmpq    %rax, %rbx
    jge     .reduce
    movq    (%rcx, %rax, 8), %rdi
    vmovsd  (%r8, %rax, 8), %xmm2
    vmulsd  (%r9, %rdi, 8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax

    jmp     .loop_vec

.reduce:
    vaddsd  %xmm1, %xmm0, %xmm0

.store_result:
    vmovsd  %xmm0, (%r10, %rsi, 8)      # y[i] = sum

    incq    %rsi
    jmp     .loop_row

.zero_row:
    vxorpd  %xmm0, %xmm0, %xmm0
    jmp     .store_result

.done:
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc
.size spmv, .-spmv
