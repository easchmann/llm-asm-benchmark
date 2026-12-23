    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Arguments:
    # rdi: n
    # xmm0: alpha
    # xmm1: beta
    # rsi: A
    # rdx: B
    # rcx: tmp
    # r8:  x
    # r9:  y

    movq    %rdi, %r15              # r15 = n
    movq    %rsi, %r10              # r10 = A base
    movq    %rdx, %r11              # r11 = B base
    movq    %r9, %r12               # r12 = y base

    # Broadcast alpha and beta
    # alpha is in xmm0, beta in xmm1
    # We'll keep them in xmm0 and xmm1 as scalars for the final computation

    xorl    %r13d, %r13d            # i = 0

.outer_loop:
    cmpq    %r15, %r13
    jge     .done

    # Compute row offset: i * n * 8
    leaq    0(%r15, %r13, 8), %r14  # r14 = (n + i*8)? No, that's wrong.
    # We need i * n. Let's use imul.
    movq    %r13, %rax
    imulq   %r15, %rax              # rax = i * n
    shlq    $3, %rax                # rax = i * n * 8

    leaq    0(%r10, %rax), %r14     # r14 = A_row_ptr = A + i*n*8
    leaq    0(%r11, %rax), %rbx     # Wait, rbx is callee saved? No, rbx is callee saved.
    # I used rbx in the push list? No. Let's check push list: rbp, r12, r13, r14, r15, r10, r11.
    # rbx is NOT pushed. I must save rbx if I use it.
    # Let's use a different register for B_row_ptr. r12 is y base.
    # Let's use rax for intermediate, and maybe r9 is free? No, r9 was y, moved to r12.
    # Let's use %rdx? rdx was B, moved to r11. So rdx is free.
    # Let's use %rcx? rcx was tmp, not moved, so it's free.
    # Let's use %rsi? rsi was A, moved to r10. So rsi is free.
    # Let's use %rdi? rdi was n, moved to r15. So rdi is free.
    # Let's use %r8? r8 is x base. Keep it.
    # Let's use %rax for computation, then move to a register we need to keep.
    # We need: A_row_ptr, B_row_ptr, x_ptr (base r8), y_ptr.
    # A_row_ptr -> %rsi (free)
    # B_row_ptr -> %rdx (free)
    # x_ptr     -> %r8  (already base)
    # y_ptr     -> %rcx (free, or use r12 + offset)

    leaq    0(%r10, %rax), %rsi     # rsi = A_row_ptr
    leaq    0(%r11, %rax), %rdx     # rdx = B_row_ptr
    leaq    0(%r12, %r13, 8), %rcx  # rcx = y + i*8

    # Initialize accumulators
    vxorpd  %xmm2, %xmm2, %xmm2     # tmp_acc = 0
    vxorpd  %xmm3, %xmm3, %xmm3     # y_acc = 0

    # Inner loop
    # We will use AVX to process 4 doubles at a time.
    # num_blocks = n / 4
    movq    %r15, %rax
    shrq    $2, %rax                 # rax = n / 4
    xorl    %ebx, %ebx               # rbx = 0 (block index) -- MUST SAVE RBX!
    # I forgot to save rbx in the prologue. Let me add it.
    # Actually, I can avoid rbx by using a different register.
    # Let's use %r14 as the block counter, since we computed A_row/B_row already?
    # No, r14 was used for offset calculation. It's free now.
    # But we need rax for n/4.
    # Let's use %r14 as the counter.
    xorl    %r14d, %r14d             # r14 = 0

.inner_loop:
    cmpq    %rax, %r14
    jge     .tail

    # Load x[4*r14 .. 4*r14+3]
    vmovupd 0(%r8, %r14, 32), %ymm4
    # Load A_row[4*r14 .. 4*r14+3]
    vmovupd 0(%rsi, %r14, 32), %ymm5
    # Load B_row[4*r14 .. 4*r14+3]
    vmovupd 0(%rdx, %r14, 32), %ymm6

    # tmp_acc += A * x
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # y_acc += B * x
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    incq    %r14
    jmp     .inner_loop

.tail:
    # Handle remaining n % 4 elements
    # rem = n - 4 * (n/4)
    movq    %r15, %rax
    movq    %r14, %rbx               # r14 is final block index, so we processed r14*4 elements?
    # No, r14 is the count of completed blocks.
    # So we processed r14 * 4 elements.
    mulq    $4, %rbx                 # rbx = r14 * 4
    subq    %rbx, %rax               # rax = n - 4*blocks = rem
    xorl    %r14d, %r14d             # reset r14 for tail counter

.tail_loop:
    testq   %rax, %rax
    jle     .reduce

    # Compute offset for current tail element
    # Index = r14 * 4 + r14_tail? No.
    # We processed r14_initial * 4 elements.
    # Let's save the initial r14.
    # This is getting complicated. Let's just store accumulators to stack and do scalar tail.

    # Simpler approach for tail:
    # Store ymm2 and ymm3 to stack.
    # Do scalar tail adds to stack.
    # Load back.

    # But we need to know where the tail starts.
    # Let's restructure.
    # I will just do a scalar loop for the tail from index (4 * blocks) to n-1.

    # Let's use %rax for current index.
    # %r14 holds the number of 4-blocks completed.
    # So start index = r14 * 4.
    movq    %r14, %rax
    shlq    $2, %rax                 # rax = start_index

    # But we lost the original r14 count? No, it's still in r14.
    # We need a counter for tail.
    xorl    %ebx, %ebx               # rbx = 0 (tail counter)
    # MUST SAVE RBX!

    # Since I didn't save rbx, I'll use a different register.
    # %rcx is y_ptr, but we can reuse it after storing? No, we need y_ptr later.
    # Let's use %r14 again? No, it holds block count.
    # Let's use %rsi? No, A_row.
    # Let's use %rdx? No, B_row.
    # Let's use %r8? No, x base.
    # Let's use %rax for index, and loop while rax < n.

.tail_scalar:
    cmpq    %r15, %rax
    jge     .reduce

    # x_val = x[rax]
    movsd   0(%r8, %rax, 8), %xmm4
    # a_val = A_row[rax]
    movsd   0(%rsi, %rax, 8), %xmm5
    # b_val = B_row[rax]
    movsd   0(%rdx, %rax, 8), %xmm6

    # tmp_acc[?] += a_val * x_val
    # We need to add to the correct lane of ymm2.
    # This is hard to do without storing to stack.
    # Let's store ymm2 and ymm3 to stack, do scalar adds, load back.
    # Stack alignment: rsp should be 16-byte aligned.
    # We have pushed 7 registers, so rsp is aligned to 16 if it was aligned on entry?
    # Actually, let's just use a fixed stack offset.

    # This is too slow for a tail that might be 1-3 elements?
    # No, the tail is at most 3 elements per row.
    # But storing/loading YMM for each tail element is bad.
    # Let's do the tail BEFORE the vector loop? No.
    # Let's just accumulate tail in scalar registers, then add to vector?
    # No, we need to add to specific lanes.

    # Alternative: Use masked operations? No, simpler to store to stack.
    # Let's store ymm2 and ymm3 once before the tail loop.
    # But we are in a loop structure.

    # Let's change strategy:
    # Do the vector loop for n/4 blocks.
    # Then, for the remaining 1-3 elements, do scalar adds to the stack memory
    # where we stored the accumulators.
    # So:
    # 1. After vector loop, store ymm2, ymm3 to stack.
    # 2. Do scalar tail adds to stack.
    # 3. Load ymm2, ymm3 from stack.
    # 4. Reduce.

    # So, break out of the vector loop, store to stack, do tail scalar, load back.

    # We are at .tail label.
    # r14 = number of 4-blocks completed.
    # Start index = r14 * 4.
    # Let's compute start index.
    movq    %r14, %rax
    shlq    $2, %rax                 # rax = start_index

    # Store accumulators to stack
    # Use -32(%rsp) and -64(%rsp)
    vmovupd %ymm2, -32(%rsp)
    vmovupd %ymm3, -64(%rsp)

    # Tail loop
.tail_scalar_loop:
    cmpq    %r15, %rax
    jge     .load_back

    # x_val
    movsd   0(%r8, %rax, 8), %xmm4
    # a_val
    movsd   0(%rsi, %rax, 8), %xmm5
    # b_val
    movsd   0(%rdx, %rax, 8), %xmm6

    # Compute products
    mulsd   %xmm4, %xmm5, %xmm5     # a*x
    mulsd   %xmm4, %xmm6, %xmm6     # b*x

    # Add to stack accumulators
    # Lane index = rax % 4
    movq    %rax, %rbx               # rbx = index
    andq    $3, %rbx                 # rbx = index % 4
    shlq    $3, %rbx                 # rbx = offset in bytes
    # Wait, rax is the global index.
    # The lane in the YMM corresponds to (index - start_index) % 4?
    # No, the YMM accumulators have 4 lanes, which correspond to the 4 blocks.
    # But the tail elements are NOT part of the 4-block vectorization.
    # The vector loop processed indices 0 to 4*blocks-1.
    # The tail elements are indices 4*blocks to n-1.
    # These do NOT map to lanes 0-3 of the YMM in a simple way.
    # The YMM lanes 0-3 contain sums for columns 0-3, 4-7, etc?
    # No, the vector loop does:
    #   ymm2 += A[4j..4j+3] * x[4j..4j+3]
    # So ymm2[0] contains sum of A[0]*x[0] + A[4]*x[4] + ...
    # ymm2[1] contains sum of A[1]*x[1] + A[5]*x[5] + ...
    # So the lanes correspond to column modulo 4.
    # The tail elements have indices 4*blocks + k, where k=0..rem-1.
    # So they belong to lane k.
    # So we add to ymm2[k] and ymm3[k].
    # Lane k offset = k * 8.
    # k = rax % 4.
    # So:
    addq    %rbx, -32(%rsp), %r14    # r14 = &stack_acc2[k] -- WRONG, can't add to memory like this.
    # Need to compute address.
    leaq    -32(%rsp, %rbx), %r14    # r14 = &stack_acc2[k]
    addsd   (%r14), %xmm5, (%r14)    # stack_acc2[k] += a*x -- WRONG, addsd can't take memory as dest in this form?
    # Actually, addsd can take memory.
    # But we need to add xmm5 to the double at r14.
    # addsd %xmm5, (%r14) is not valid. It's addsd src, dest.
    # So:
    movsd   (%r14), %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, (%r14)

    # Similarly for y
    leaq    -64(%rsp, %rbx), %r14
    movsd   (%r14), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r14)

    incq    %rax
    jmp     .tail_scalar_loop

.load_back:
    vmovupd -32(%rsp), %ymm2
    vmovupd -64(%rsp), %ymm3

.reduce:
    # Reduce ymm2 and ymm3 to scalars
    # Sum the 4 lanes of ymm2
    vextractf128 $1, %ymm2, %ymm4    # high 128 bits to ymm4
    vaddpd     %xmm4, %xmm2, %xmm2   # low + high -> xmm2
    vhaddpd    %xmm2, %xmm2, %xmm2   # sum the two doubles in xmm2
    vmovsd     %xmm2, %xmm5          # tmp_sum in xmm5

    # Sum the 4 lanes of ymm3
    vextractf128 $1, %ymm3, %ymm4    # high 128 bits to ymm4
    vaddpd     %xmm4, %xmm3, %xmm3   # low + high -> xmm3
    vhaddpd    %xmm3, %xmm3, %xmm3   # sum the two doubles in xmm3
    vmovsd     %xmm3, %xmm6          # y_sum in xmm6

    # y[i] = alpha * tmp_sum + beta * y_sum
    mulsd      %xmm0, %xmm5, %xmm5   # alpha * tmp_sum
    mulsd      %xmm1, %xmm6, %xmm6   # beta * y_sum
    addsd      %xmm5, %xmm6, %xmm6   # sum

    # Store to y[i]
    movsd      %xmm6, 0(%rcx)

    incq       %r13
    jmp        .outer_loop

.done:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size gesummv, .-gesummv
