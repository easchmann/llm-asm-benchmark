.text
.globl spmv
.type spmv, @function
spmv:
    pushq %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    movq %rdx, %rbx        # rbx = rowptr (callee-saved)
    movq %rdi, %r10        # r10 = nrows
    movq 16(%rsp), %r11    # r11 = y (7th argument, after return address and saved rbx)
    # rcx = col (already)
    # r8  = val (already)
    # r9  = x   (already)
    xorq %rdi, %rdi        # i = 0

.Lloop_row:
    cmpq %r10, %rdi
    jge .Lend_loop

    movq (%rbx,%rdi,8), %rax       # rowptr[i]
    movq 8(%rbx,%rdi,8), %rdx      # rowptr[i+1]
    xorpd %xmm0, %xmm0             # accumulator = 0.0

    cmpq %rdx, %rax
    jge .Lstore

.Linner_loop:
    movq (%rcx,%rax,8), %rsi       # col[k]
    movsd (%r8,%rax,8), %xmm1      # val[k]
    movsd (%r9,%rsi,8), %xmm2      # x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    cmpq %rdx, %rax
    jl .Linner_loop

.Lstore:
    movsd %xmm0, (%r11,%rdi,8)     # y[i] = accumulator
    incq %rdi
    jmp .Lloop_row

.Lend_loop:
    popq %rbx
    .cfi_def_cfa_offset 8
    ret
.size spmv, .-spmv
