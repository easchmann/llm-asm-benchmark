    .globl gesummv
    .text
    .p2align 4

gesummv:
    # System V ABI arguments:
    # %rdi = n
    # %rsi = alpha
    # %rdx = beta
    # %rcx = A
    # %r8   = B
    # %r9   = tmp
    # stack: x (8(%rsp) after push rbp), y (16(%rsp) after push rbp)

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (x, y) before adjusting rbp further
    # After push %rbp, rbp points to saved rbp
    # rsp = rbp - 32 (4 pushes of 8 bytes)
    # x is at rbp - 8 (first stack arg after saved rbp and saved regs)
    # Actually let's recompute:
    # Original stack pointer on entry: let's call it rsp0
    # push %rbp: rsp = rsp0 - 8, rbp = rsp0
    # push %r12: rsp = rsp0 - 16
    # push %r13: rsp = rsp0 - 24
    # push %r14: rsp = rsp0 - 32
    # push %r15: rsp = rsp0 - 40
    # x was at rsp0 + 8, which is rbp + 8
    # y was at rsp0 + 16, which is rbp + 16

    movq    8(%rbp), %r12      # x pointer
    movq    16(%rbp), %r13     # y pointer

    # Move pointers to callee-saved registers
    movq    %rcx, %r14         # A
    movq    %r8, %r15          # B

    # Load alpha and beta into XMM registers for later use
    # We'll keep them on stack or reload each iteration
    # For simplicity, store alpha/beta in memory and reload, or use extra XMM regs
    # Since we need them only at the end of each outer loop iteration,
    # we can reload from stack each time or keep in XMM if not clobbered.
    # XMM0-3 are used as temporaries in inner loop, so we can't keep alpha/beta there.
    # Let's store them in rax/rbx? No, we need those.
    # Better: just reload from rbp each outer iteration.

    # Precompute row stride in bytes: n * 8
    # %rdi = n
    movq    %rdi, %rax
    salq    $3, %rax           # rax = n * 8 (bytes per row)
    movq    %rax, %r10         # Save stride for later? r10 is caller-saved but we can use it
                               # Actually, we only need it for pointer advancement, which
                               # we'll do by adding n*8 each outer iteration.

    # Outer loop: i = 0 to n-1
    # %r11 will be our outer loop counter (i)
    # We'll use %r14 for A row pointer, %r15 for B row pointer
    # Initialize row pointers to A and B
    # They are already in r14 and r15.

    movq    $0, %r11           # i = 0
    movq    %rdi, %r9          # Wait, r9 was tmp. Let's use a different reg.
                               # We need n for the loop condition.
                               # Let's save n in a callee-saved reg or reload.
                               # We already pushed r12-r15. Let's use rax for n?
                               # No, rax was used for stride. Let's just keep n in rdi?
                               # But we clobber rdi? No, we didn't.
                               # Actually, rdi still has n. Let's verify.
                               # We used rcx, r8, r9 for args, then moved rcx->r14, r8->r15.
                               # rdi is still n. Good.

outer_loop:
    # Inner loop: compute dot products for row i
    # Zero out accumulators
    # xmm4 = tmp_even, xmm5 = tmp_odd, xmm6 = y_even, xmm7 = y_odd
    xorps   %xmm4, %xmm4
    xorps   %xmm5, %xmm5
    xorps   %xmm6, %xmm6
    xorps   %xmm7, %xmm7

    # j = 0
    xorq    %rcx, %rcx         # rcx = j (inner loop counter)

    # Main vector loop: process 2 elements at a time
    # While j + 1 < n (i.e., j < n - 1)
    # Let's precompute n-1 for comparison
    movq    %rdi, %rax
    decq    %rax               # rax = n - 1

inner_loop_vec:
    cmpq    %rcx, %rax
    jge     inner_loop_end     # if j >= n-1, exit vector loop

    # Load x[j] and x[j+1]
    movapd  (%r12, %rcx, 8), %xmm0
    # Load A[i*n + j] and A[i*n + j + 1]
    movapd  (%r14, %rcx, 8), %xmm1
    # Load B[i*n + j] and B[i*n + j + 1]
    movapd  (%r15, %rcx, 8), %xmm2

    # xmm0 = [x[j], x[j+1]]
    # xmm1 = [A[j], A[j+1]]
    # xmm2 = [B[j], B[j+1]]

    # Multiply A*x
    mulpd   %xmm0, %xmm1       # xmm1 = [A[j]*x[j], A[j+1]*x[j+1]]
    # Multiply B*x
    mulpd   %xmm0, %xmm2       # xmm2 = [B[j]*x[j], B[j+1]*x[j+1]]

    # Accumulate
    # Even indices (low lane) go to xmm4 (tmp_even) and xmm6 (y_even)
    # Odd indices (high lane) go to xmm5 (tmp_odd) and xmm7 (y_odd)
    # For low lane:
    addsd   %xmm1, %xmm4       # tmp_even += A[j]*x[j]
    addsd   %xmm2, %xmm6       # y_even += B[j]*x[j]
    # For high lane, we need to extract or use different instruction
    # Let's use movhlps to move high to low, but that destroys xmm1
    # Better: use two separate adds by shifting or using 128-bit operations
    # Since we have separate accumulators for even/odd, we can:
    #   addpd would add both lanes to both accumulators, which is wrong.
    # We need to add low lane to acc_even and high lane to acc_odd.
    # One way:
    #   movhlps %xmm1, %xmm1  # now xmm1 low = old high
    #   addsd %xmm1, %xmm5    # tmp_odd += A[j+1]*x[j+1]
    # But we already used xmm1 for the low part. We need to be careful.
    # Let's reload or use a temp.
    # Actually, we can do:
    #   movapd %xmm1, %xmm3   # save A*x
    #   addsd %xmm3, %xmm4    # low
    #   movhlps %xmm3, %xmm3  # high to low
    #   addsd %xmm3, %xmm5    # high

    # Let me redo this more carefully.
    # We have xmm1 = [A[j]*x[j], A[j+1]*x[j+1]]
    # We want:
    #   xmm4 (even) += A[j]*x[j]  (low)
    #   xmm5 (odd)  += A[j+1]*x[j+1] (high)

    # Use a temp register xmm3
    movapd  %xmm1, %xmm3
    addsd   %xmm3, %xmm4       # tmp_even += low
    movhlps %xmm3, %xmm3       # move high to low
    addsd   %xmm3, %xmm5       # tmp_odd += high

    # Similarly for y
    movapd  %xmm2, %xmm3
    addsd   %xmm3, %xmm6       # y_even += low
    movhlps %xmm3, %xmm3       # move high to low
    addsd   %xmm3, %xmm7       # y_odd += high

    # Advance j by 2
    addq    $2, %rcx
    jmp     inner_loop_vec

inner_loop_end:
    # Scalar tail: if j < n, process one more element
    cmpq    %rcx, %rdi
    jge     inner_loop_done

    # Load x[j]
    movsd   (%r12, %rcx, 8), %xmm0
    # Load A[i*n + j]
    movsd   (%r14, %rcx, 8), %xmm1
    # Load B[i*n + j]
    movsd   (%r15, %rcx, 8), %xmm2

    # Multiply
    mulsd   %xmm0, %xmm1       # A[j]*x[j]
    mulsd   %xmm0, %xmm2       # B[j]*x[j]

    # Determine if this index is even or odd to add to correct accumulator
    # If j is even, add to even accumulators; if odd, to odd.
    # Check low bit of j
    testq   $1, %rcx
    je      tail_even

tail_odd:
    addsd   %xmm1, %xmm5       # tmp_odd += A[j]*x[j]
    addsd   %xmm2, %xmm7       # y_odd += B[j]*x[j]
    jmp     inner_loop_done

tail_even:
    addsd   %xmm1, %xmm4       # tmp_even += A[j]*x[j]
    addsd   %xmm2, %xmm6       # y_even += B[j]*x[j]

inner_loop_done:
    # Sum up the accumulators
    # tmp_i = tmp_even + tmp_odd
    # tmp_even is in low 64 bits of xmm4, tmp_odd in low 64 bits of xmm5
    # We used addsd so only low 64 bits are valid.
    # Actually, with our even/odd split, each accumulator holds a sum of same-parity indices.
    # But wait, in the vector loop, we added low lane (even j) to xmm4 and high lane (odd j) to xmm5.
    # So xmm4 holds sum of A[j]*x[j] for even j in vector iterations.
    # xmm5 holds sum for odd j.
    # But each "even j" in the vector sense means j=0,2,4,... within the vector loop.
    # So we just need to add xmm4 and xmm5 together for the total tmp sum.
    # Similarly for y: xmm6 + xmm7.

    addsd   %xmm5, %xmm4       # xmm4 = total tmp sum
    addsd   %xmm7, %xmm6       # xmm6 = total y sum

    # Now xmm4 holds tmp[i], xmm6 holds y[i] (before alpha/beta combination)
    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    # Reload alpha and beta from stack
    # alpha was at original rsi, beta at rdx
    # But we didn't save them. Let's reload from rbp? No, they were in registers.
    # We need to have saved alpha/beta. Let's push them on entry or use memory.
    # Since we can't call other functions and want to keep it simple,
    # let's just store alpha/beta on the stack at the beginning.

    # Actually, I realize I didn't save alpha/beta properly. Let me fix the prologue.
    # For now, assume we can reload them. But we clobbered rsi/rdx?
    # rsi and rdx are caller-saved, so we could have used them, but we moved rcx/r8 to r14/r15.
    # rsi and rdx still hold alpha/beta if we didn't use them. Let's check:
    # In the inner loop, we used xmm registers and rcx/rax. rsi/rdx were untouched.
    # So rsi=alpha, rdx=beta still valid.

    # Load alpha into xmm0
    movq    %rsi, %xmm0
    # Load beta into xmm1
    movq    %rdx, %xmm1

    # alpha * tmp[i]
    mulsd   %xmm4, %xmm0       # xmm0 = alpha * tmp
    # beta * y[i]
    mulsd   %xmm6, %xmm1       # xmm1 = beta * y
    # Sum
    addsd   %xmm1, %xmm0       # xmm0 = alpha*tmp + beta*y

    # Store to y[i]
    # y pointer is r13, i is r11
    movq    %r11, %rax
    salq    $3, %rax           # rax = i * 8
    movsd   %xmm0, (%r13, %rax)

    # Advance outer loop
    # i++
    incq    %r11
    # Advance A and B row pointers by n*8 bytes
    # We need n*8. We computed it as rax earlier but clobbered rax.
    # Let's recompute or save it. Let's save n*8 in a callee-saved reg.
    # We can use r12? No, r12 is x. r13 is y. r14 is A, r15 is B.
    # Let's use rbx? It's caller-saved, but we can save it if needed.
    # Actually, we can just recompute: n is in rdi.
    movq    %rdi, %rax
    salq    $3, %rax           # rax = n * 8
    addq    %rax, %r14         # A row pointer += n*8
    addq    %rax, %r15         # B row pointer += n*8

    # Loop back
    cmpq    %rdi, %r11         # compare i with n
    jl      outer_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
