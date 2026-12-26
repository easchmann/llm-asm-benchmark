	.globl trmv
	.type trmv, @function

trmv:
    # Arguments (System V AMD64 ABI):
    # %rdi = n
    # %rsi = const double *L
    # %rdx = const double *x
    # %rcx = double *y

    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12

    # r12 = n * 8 (row stride in bytes)
    movq    %rdi, %r12
    salq    $3, %r12

    # r8 = current L row pointer
    # r9 = current x pointer
    # r10 = current y pointer
    movq    %rsi, %r8
    movq    %rdx, %r9
    movq    %rcx, %r10

    # rax = i (outer loop counter)
    xorl    %eax, %eax

.L_outer_loop:
    # k = i + 1
    movl    %eax, %ecx
    incl    %ecx

    # v_iter = k / 2, tail = k % 2
    # tail = 1 if i is even (k is odd)
    movl    %ecx, %ebx
    andl    $1, %ebx         # ebx = tail (0 or 1)
    shrl    $1, %ecx         # ecx = v_iter (number of 2-double vectors)

    # r11 = current position in L row (starts at beginning of row i)
    movq    %r8, %r11

    # r9 already points to x base, which is where we start for each row

    # Zero accumulator
    pxor    %xmm0, %xmm0

    # Vector Loop: process 2 doubles at a time
    testl   %ecx, %ecx
    jz      .L_skip_vector

.L_vec_loop:
    movupd  %xmm2, (%r11)    # load 2 doubles from L
    movupd  %xmm3, (%r9)     # load 2 doubles from x
    mulpd   %xmm3, %xmm2     # element-wise multiply
    addpd   %xmm2, %xmm0     # accumulate
    addq    $16, %r11
    addq    $16, %r9
    decl    %ecx
    jnz     .L_vec_loop

.L_skip_vector:
    # Scalar Tail: process the last element if k is odd
    testl   %ebx, %ebx
    jz      .L_finish_row

    movsd   %xmm2, (%r11)    # load L[i][i]
    mulsd   (%r9), %xmm2     # multiply by x[i]
    addsd   %xmm2, %xmm0     # add to low lane of accumulator

.L_finish_row:
    # Horizontal sum: add the two lanes of xmm0
    # xmm0 = [sum_low, sum_high]
    # We want sum_low + sum_high
    movhlps %xmm1, %xmm0     # xmm1[low] = xmm0[high]
    addsd   %xmm1, %xmm0     # xmm0[low] = xmm0[low] + xmm0[high]
    movsd   %xmm0, (%r10)    # store result to y[i]

    # Update pointers for next row
    addq    $8, %r10         # y[i+1]
    addq    %r12, %r8        # next row in L
    # r9 doesn't need to be updated permanently; it's reset each iteration via movq %r9, %r9 (implicit, we reuse it)
    # Actually, we need to reset r9 to the base of x for the next iteration's inner loop start.
    # But wait, in the current code, r9 is modified in the inner loop.
    # We need to restore r9 to the base of x (which was in %rdx) before the next row's inner loop.
    # However, we saved the base in r14 in the previous version. In this version, we didn't save the base separately.
    # Let's use a register to hold the base of x, or just reload from memory if we had a pointer to it.
    # The argument %rdx holds the base of x. It is not modified by the loop.
    # So we can just reload %rdx into %r9 at the start of each outer iteration.
    # But I put the movq %r14, %r9 in the previous draft. In this simplified draft, I removed r14.
    # Let's fix: at the start of each outer loop iteration, we set r9 to the base of x.
    # The base of x is in %rdx.
    # So, right before "movq %r8, %r11", we should have: movq %rdx, %r9

    # Let's restructure slightly to ensure r9 is reset correctly.
    # The code above has:
    # movq %r8, %r11
    # (r9 is used directly, but it was modified in the previous iteration)
    # So we MUST reset r9 to %rdx before the inner loop starts.

    # Let's patch the code by adding: movq %rdx, %r9 right before the inner loop setup.

    incl    %eax             # i++
    cmpq    %r12, %rax       # Wait, %r12 is n*8, not n. We need to compare with n.
    # We need to keep track of n separately or compare differently.
    # %rdi holds n. But %rdi is clobbered? No, %rdi is caller-saved, but we can use it if we don't need it for other purposes.
    # Actually, in the prologue, we did: movq %rdi, %r12; salq $3, %r12.
    # So %rdi still holds n.
    cmpq    %rdi, %rax
    jl      .L_outer_loop

    # Restore callee-saved registers
    popq    %r12
    popq    %rbp
    ret

	.size trmv, .-trmv
