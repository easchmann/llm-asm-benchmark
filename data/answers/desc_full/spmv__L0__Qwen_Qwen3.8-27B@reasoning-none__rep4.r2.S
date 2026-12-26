    .text
    .globl spmv
    .type spmv, @function

spmv:
    # System V AMD64 ABI:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %rd10 is not a valid register; the 7th argument (y) is on the stack
    # Actually, let me reconsider. In System V AMD64:
    # The first 6 integer arguments are in %rdi, %rsi, %rdx, %rcx, %r8, %r9
    # The 7th integer argument is on the stack at 8(%rsp)
    # But wait - let me count: nrows, ncols, rowptr, col, val, x, y = 7 args
    # So y is the 7th argument, which goes on the stack at 8(%rsp) after the function prologue

    # Let's save callee-saved registers
    pushq %rbx
    pushq %r12

    # Load y pointer from stack (7th argument)
    movq 8(%rsp), %r11      # %r11 = y pointer

    # %rax = i (current row index)
    xorl %eax, %eax

.spmpv_outer:
    # Compare i with nrows
    cmpq %rdi, %rax
    jge .spmpv_done

    # Load rowptr[i] and rowptr[i+1]
    # rowptr is in %rdx, each element is 8 bytes
    movq (%rdx, %rax, 8), %rbx       # %rbx = rowptr[i]
    leaq 8(%rdx, %rax, 8), %r11      # %r11 = &rowptr[i+1]
    movq (%r11), %r11                # %r11 = rowptr[i+1]

    # Initialize s = 0.0
    xorpd %xmm0, %xmm0

    # If the row is empty, s remains 0
    cmpq %rbx, %r11
    je .spmpv_store_y

    # Inner loop: k from rowptr[i] to rowptr[i+1]-1
    movq %rbx, %r12                   # %r12 = k = rowptr[i]

.spmpv_inner_loop:
    # Load col[k]
    movq (%rcx, %r12, 8), %r13       # %r13 = col[k]

    # Load x[col[k]]
    movsd (%r9, %r13, 8), %xmm1      # %xmm1 = x[col[k]]

    # Load val[k]
    movsd (%r8, %r12, 8), %xmm2      # %xmm2 = val[k]

    # Multiply and accumulate
    mulsd %xmm2, %xmm1                # %xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0                # %xmm0 += val[k] * x[col[k]]

    # Increment k
    incq %r12

    # Check if k < rowptr[i+1]
    cmpq %r11, %r12
    jl .spmpv_inner_loop

.spmpv_store_y:
    # y[i] = s
    # y pointer is in %r11, but we overwrote it. We need to reload or use a different register
    # Wait, I used %r11 for both rowptr[i+1] and y pointer. Let me fix this.
    # Actually, I should use a different register for y. Let me use %r14 or reload.
    # Hmm, I need to rethink the register allocation.

    # Let me use %r14 for y pointer instead
    # But I already stored y in %r11 earlier. Let me just reload it or use a better approach.
    # Actually, the issue is that I overwrote %r11. Let me use %r13 for something else.
    # Wait, I'm using %r13 for col[k]. Let me use %r14 for y.

    # Reload y from stack
    movq 8(%rsp), %r14                # %r14 = y pointer
    movsd %xmm0, (%r14, %rax, 8)

    # Increment i
    incq %rax

    jmp .spmpv_outer

.spmpv_done:
    popq %r12
    popq %rbx
    ret

    .size spmv, .-spmv
