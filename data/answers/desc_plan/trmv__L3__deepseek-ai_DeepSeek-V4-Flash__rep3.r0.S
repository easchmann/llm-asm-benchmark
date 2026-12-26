.globl trmv
.text

trmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13

    # rdi = n, rsi = L, rdx = x, rcx = y
    # Compute row stride in bytes: n * 8
    imulq $8, %rdi, %r12          # r12 = n * 8

    # i = 0 (rbx = i)
    xorl %ebx, %ebx

outer_loop:
    cmpq %rdi, %rbx               # if i >= n, done
    jge done

    # r13 = L + i * row_stride_bytes
    movq %rsi, %r13
    imulq %r12, %rbx              # rbx = i * row_stride_bytes (temporary!)
    addq %rbx, %r13               # r13 = &L[i][0]
    # restore i from rbx? We clobbered rbx. Recompute: i = original, we still need it.
    # Better: keep i in a separate register or recompute. Use r13 for row start and keep i in rbx.
    # Fix: save original i before clobbering.
    # We'll restructure: keep i in rbx throughout, use another temp for offset.

    # Better approach: use r13 = L + i*n*8 inside loop, and rederive i if needed.
    # Let's recompute i from r13? That's messy. Let's just use a separate register for offset.
    # We'll rewrite with r13 holding row pointer, and use r12 for stride, rbx for i.
    # Since we clobbered rbx above, restore: rbx = (r13 - rsi) / r12
    subq %rsi, %r13
    xorq %rdx, %rdx               # clear rdx for division (not used)
    movq %r13, %rax
    cqto
    idivq %r12                    # rax = (r13 - rsi) / r12 = i
    movq %rax, %rbx               # restore i in rbx
    addq %rsi, %r13               # r13 = &L[i][0] again

    # Now r13 = L_row, rbx = i, r12 = stride bytes
    # scalar_sum = 0.0 (xmm0)
    xorpd %xmm0, %xmm0

    # vector_acc = 0.0 (ymm1)
    vxorps %ymm1, %ymm1, %ymm1

    # j = 0 (use r10 for j)
    xorl %r10d, %r10d

    # while (j+3 <= i): process 4 columns at a time
    movq %rbx, %rax               # rax = i
    subq $3, %rax                 # rax = i-3
    cmpq %rax, %r10
    jg vector_done                # if j > i-3, skip vector loop

vector_loop:
    # load 4 doubles from L_row + j*8
    movq %r13, %r11
    imulq $8, %r10, %r9
    addq %r9, %r11                # r11 = &L[i][j]
    vmovupd (%r11), %ymm2

    # load 4 doubles from x + j*8
    movq %rdx, %r11
    addq %r9, %r11                # r11 = &x[j]
    vmovupd (%r11), %ymm3

    # multiply and accumulate
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1

    # j += 4
    addq $4, %r10

    # continue while j <= i-3
    movq %rbx, %rax
    subq $3, %rax
    cmpq %rax, %r10
    jle vector_loop

vector_done:
    # reduce ymm1 (4 doubles) to scalar in xmm0
    vextractf128 $1, %ymm1, %xmm2   # high 2 doubles
    vaddpd %xmm2, %xmm1, %xmm1      # lower 2 + high 2
    vunpckhpd %xmm1, %xmm1, %xmm2   # high double of xmm1
    vaddsd %xmm2, %xmm1, %xmm0      # scalar sum in xmm0 low

    # scalar tail loop: while (j <= i)
    cmpq %rbx, %r10
    jg scalar_done

scalar_loop:
    # load L[i][j]
    movq %r13, %r11
    imulq $8, %r10, %r9
    addq %r9, %r11
    movsd (%r11), %xmm1

    # load x[j]
    movq %rdx, %r11
    addq %r9, %r11
    movsd (%r11), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r10
    cmpq %rbx, %r10
    jle scalar_loop

scalar_done:
    # store y[i] = xmm0
    movq %rcx, %r11
    imulq $8, %rbx, %r9
    addq %r9, %r11
    movsd %xmm0, (%r11)

    # i++
    incq %rbx
    jmp outer_loop

done:
    # restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbx
    ret
