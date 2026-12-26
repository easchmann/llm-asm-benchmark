.globl spmv

spmv:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Set base registers from arguments
    movq %rdx, %rbx        # rowptr
    movq %rcx, %r12        # col
    movq %r8,  %r13        # val
    movq %r9,  %r15        # x
    movq 8(%rsp), %r14     # y (after 5 pushes, the y pointer is at offset 8 from current rsp)

    xorq %rdi, %rdi        # i = 0 (row index)

.row_loop:
    cmpq %rdi, %rdi        # placeholder, will use nrows from original rdi
    # But rdi was overwritten; we need to save nrows. Let's save it in a register.
    # We'll use rsi for nrows (since rsi was the original ncols, now free)
    # Actually, we need a different approach. Let's store nrows in a stack slot.
    # But we've already pushed 5 registers. Let's just save nrows in r11.
    # We need to redo this properly.

    # Reload from original arguments — we can use the stack for nrows
    # The original rdi (nrows) is needed later. We'll save it in r11.
    # But r11 is caller-saved, so we can use it freely.
    # Let's start over with a cleaner approach.

    # Actually, let's store nrows in a callee-saved register we're already using before we overwrite rdi.
    # We can use rbp, but we didn't push it. Let's just adjust: use r10 for i and keep nrows in rdi.

# Redo properly:
.globl spmv
spmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments we need later
    movq %rdx, %rbx        # rowptr
    movq %rcx, %r12        # col
    movq %r8,  %r13        # val
    movq %r9,  %r15        # x
    movq 8(%rsp), %r14     # y (after 5 pushes)

    # Use rdi as loop counter (i), keep nrows in rsi
    movq %rdi, %rsi        # rsi = nrows (overwrite target, we don't need original ncols)
    # We'll use r10 as pointer for inner loop index j

    xorq %rdi, %rdi        # i = 0

.row_loop:
    cmpq %rsi, %rdi        # i >= nrows?
    jge .done

    # Load rowptr[i] and rowptr[i+1]
    movq (%rbx,%rdi,8), %rax      # start = rowptr[i]
    movq 8(%rbx,%rdi,8), %rcx     # end = rowptr[i+1]

    cmpq %rax, %rcx
    je .empty_row

    # Initialize sum = 0.0
    xorpd %xmm0, %xmm0

    # Inner loop: j = start to end-1
    movq %rax, %r10               # j = start
.inner_loop:
    cmpq %rcx, %r10               # j >= end?
    jge .inner_done

    # Load col[j]
    movq (%r12,%r10,8), %r8       # c = col[j]

    # Load val[j]
    movsd (%r13,%r10,8), %xmm1    # a = val[j]

    # Load x[c]
    movsd (%r15,%r8,8), %xmm2     # x[c]

    # a * x[c]
    mulsd %xmm2, %xmm1

    # sum += a * x[c]
    addsd %xmm1, %xmm0

    incq %r10
    jmp .inner_loop

.inner_done:
    # Store sum to y[i]
    movsd %xmm0, (%r14,%rdi,8)
    jmp .next_row

.empty_row:
    # y[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r14,%rdi,8)

.next_row:
    incq %rdi
    jmp .row_loop

.done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
