    .text
    .globl spmv
spmv:
    // Save callee-saved registers we use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp   // align stack

    // Arguments: rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
    //              r8 = val, r9 = x, 8(%rsp) = y (after pushes)
    // But we already pushed 6 registers and sub 8, so:
    // Original stack: return addr + arguments in registers only
    // After pushq %rbx..%r15 (6 pushes): rsp points to saved r15, then r14, r13, r12, rbp, rbx
    // We need y from the stack. It's at original rsp+8 (since return addr is at rsp+0)
    // After 6 pushes, original rsp+8 is now at (rsp + 6*8 + 8) = rsp+56? Let's compute:
    // Original rsp after call: return_addr at (rsp_orig)
    // We push rbx: rsp_orig-8, then rbp: -16, r12:-24, r13:-32, r14:-40, r15:-48
    // Then sub $8: rsp = rsp_orig-56.
    // The argument y is at original rsp+8 (since first stack arg after return address)
    // That location is (rsp+56+8) = rsp+64? Careful: rsp now = rsp_orig-56, so original rsp+8 = rsp+56+8 = rsp+64.
    // So y = (%rsp+64)

    movq %rdi, %r15          // nrows
    movq %rsi, %r14          // ncols (unused mostly)
    movq %rdx, %r13          // rowptr
    movq %rcx, %r12          // col
    movq %r8, %rbx           // val
    movq %r9, %rbp           // x
    movq 64(%rsp), %r10      // y

    xorl %r11d, %r11d        // i = 0
    testq %r15, %r15
    jz .Lend

.Lloop_i:
    // i = r11
    movq (%r13,%r11,8), %rax     // rowptr[i]
    movq 8(%r13,%r11,8), %rdx    // rowptr[i+1]
    cmpq %rdx, %rax
    jae .Lempty_row               // if start >= end, s=0

    // Initialize accumulator for this row
    xorpd %xmm0, %xmm0           // s = 0.0
    movq %rax, %rcx              // k = start

.Lloop_k:
    // int64 index = col[k]
    movq (%r12,%rcx,8), %rsi     // col[k]
    // double v = val[k]
    movsd (%rbx,%rcx,8), %xmm1   // val[k]
    // double xv = x[index]
    movsd (%rbp,%rsi,8), %xmm2   // x[col[k]]
    // multiply and add
    mulsd %xmm2, %xmm1           // val[k] * x[col[k]]
    addsd %xmm1, %xmm0           // s += ...
    incq %rcx
    cmpq %rdx, %rcx
    jl .Lloop_k

    // store y[i] = s
    movsd %xmm0, (%r10,%r11,8)
    jmp .Lnext_i

.Lempty_row:
    // s=0
    xorps %xmm0, %xmm0
    movsd %xmm0, (%r10,%r11,8)

.Lnext_i:
    incq %r11
    cmpq %r15, %r11
    jl .Lloop_i

.Lend:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size spmv, .-spmv
