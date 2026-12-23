    .text
    .globl spmv
    .type spmv, @function

spmv:
    # System V AMD64:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # (%rsp+8) = y

    # Save callee-saved
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    # Load y
    movq 8(%rbp), %r15      # r15 = y

    # Load and save arguments in callee-saved/other regs
    movq %rdi, %r13         # r13 = nrows
    movq %rdx, %r14         # r14 = rowptr
    movq %rcx, %r12         # r12 = col
    movq %r8, %r11          # r11 = val
    movq %r9, %r10          # r10 = x

    # i = 0
    movq $0, %rax

.Louter_loop:
    # start = rowptr[i], end = rowptr[i+1]
    leaq (%r14,%rax,8), %rcx
    movq (%rcx), %rdx           # ddx = start
    movq 8(%rcx), %r8           # r8 = end (temp, we have r11=val, r10=x)
    
    # Hmm, r8 is being reused. Let me use different regs.
    # Let me use rbx for start, and keep end in another.
    
    # Let me redo:
    # r13 = nrows, r14 = rowptr, r15 = y, r12 = col, r11 = val, r10 = x
    # Available: rax, rcx, rdx, rsi, rdi, rbx, and we saved r10,r11,r12,r13,r14,r15
    # Also rbp, rsp.

    # Let me use:
    # rax = i
    # rbx = start
    # rcx = end
    # rdx = k (inner loop var)
    
    leaq (%r14,%rax,8), %rsi    # &rowptr[i]
    movq (%rsi), %rbx           # rbx = start
    movq 8(%rsi), %rcx          # rcx = end

    # Accumulator = 0.0
    xorpd %xmm0, %xmm0

    # Inner loop
    movq %rbx, %rdx

.Linner_loop:
    cmpq %rdx, %rcx
    jge .Linner_done

    # idx = col[rdx]
    movq (%r12,%rdx,8), %rsi    # rsi = col[k] (temp, but rsi was used above... it's fine, we're in inner loop)
    
    # v = val[rdx]
    movsd (%r11,%rdx,8), %xmm1  # xmm1 = val[k]
    
    # xval = x[col[k]]
    movsd (%r10,%rsi,8), %xmm2  # xmm2 = x[col[k]]
    
    # acc += v * xval
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp .Linner_loop

.Linner_done:
    # y[i] = acc
    movsd %xmm0, (%r15,%rax,8)

    incq %rax
    cmpq %rax, %r13
    jl .Louter_loop

    # Epilogue
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    movq %rbp, %rsp
    popq %rbp
    ret

    .size spmv, .-spmv
