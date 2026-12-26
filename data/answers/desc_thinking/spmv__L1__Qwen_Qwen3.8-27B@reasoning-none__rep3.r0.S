    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments (System V x86-64):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # [rsp+8] = y

    # Save callee-saved registers and the stack argument
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load y from stack
    movq 48(%rsp), %r15    # y (7th arg: 8 args total, 6 in regs, 1 on stack)
                            # rsp points to pushed rbx, so original rsp+8 is 8(%rbp)
                            # Actually: after push rbp, rsp = orig_rsp - 8
                            # after push rbx, rsp = orig_rsp - 16
                            # ... 5 more pushes = orig_rsp - 56
                            # y was at orig_rsp + 8
                            # So y is at (%rsp) + 56 - 8 + 8 = (%rsp) + 56
                            # Let me just compute: orig_rsp = rsp + 56 (5 pushes after rbp? No)
                            # Let me count: push rbp, push rbx, push r12, push r13, push r14, push r15 = 6 pushes
                            # So rsp = orig_rsp - 48
                            # y at orig_rsp + 8 = rsp + 48 + 8 = rsp + 56

    movq 56(%rsp), %r15    # y

    # Map registers:
    # r13 = nrows
    # r12 = rowptr
    # rbx = col
    # r14 = val
    # r9  = x (still in r9)
    # r15 = y
    # rsi = ncols (not needed for this algorithm)

    movq %rdi, %r13         # r13 = nrows
    movq %rdx, %r12         # r12 = rowptr
    movq %rcx, %rbx         # rbx = col
    movq %r8, %r14          # r14 = val

    # Main loop: for i = 0 to nrows-1
    movq $0, %rdi           # rdi = i

.L_outer:
    cmpq %r13, %rdi
    jge .L_done

    # rax = rowptr[i]
    movq (%r12, %rdi, 8), %rax
    # rcx = rowptr[i+1]
    leaq 1(%rdi), %rdi
    movq (%r12, %rdi, 8), %rcx
    decq %rdi               # rdi = i again

    # Accumulator
    xorps %xmm0, %xmm0      # sum = 0.0 (use xmm for SSE2, but we can use ymm for AVX)
                            # Let's use AVX: vxorps %ymm0, %ymm0, %ymm0
    vxorps %ymm0, %ymm0, %ymm0

    # Inner loop: for k = rax to rcx-1
    movq %rax, %rdx         # rdx = k

.L_inner:
    cmpq %rcx, %rdx
    jge .L_store_y

    # col_k = col[rdx]
    movq (%rbx, %rdx, 8), %rax
    # x_val = x[col_k]
    movsd (%r9, %rax, 8), %xmm1
    # val_k = val[rdx]
    movsd (%r14, %rdx, 8), %xmm2
    # sum += val_k * x_val
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    jmp .L_inner

.L_store_y:
    # y[i] = sum
    movsd %xmm0, (%r15, %rdi, 8)
    incq %rdi
    jmp .L_outer

.L_done:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    movq %rbp, %rsp
    popq %rbp
    ret

    .size spmv, .-spmv
