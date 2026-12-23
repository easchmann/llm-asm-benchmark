    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Arguments (System V AMD64):
    #   rdi = m
    #   rsi = n
    #   rdx = A (const double *)
    #   rcx = s (double *)
    #   r8  = q (double *)
    #   r9  = p (const double *)
    #   r10 (stack) = r (const double *)
    #
    # Save callee-saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %r10, -8(%rsp)      # save r pointer from r10 to stack (in case we need it)
    # Actually, let's use dedicated registers:
    #   r12 = m
    #   r13 = n
    #   r14 = A
    #   r15 = s
    #   rbx = q
    #   rbp = p (using rbp as general purpose after pushing)
    #   r10 = r
    #
    # Let me redo this more carefully.
    # We'll save all callee-saved regs and use them.

    # Actually, let me restart with cleaner register allocation:
    #   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack = r
    #
    # Callee-saved: rbx, rbp, r12-r15
    # We'll use:
    #   r12 = m
    #   r13 = n
    #   r14 = A
    #   r15 = s
    #   rbx = q
    #   rbp = p
    #   rsi = r (we'll load it from stack)
    #
    # Wait, let me be more careful. Let me just load r from the stack.

    # Let me redo the prologue properly
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp

    # Proper prologue:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into registers
    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = s
    movq    %r8,  %rbx        # rbx = q
    movq    %r9,  %rbp        # rbp = p
    movq    8(%rsp), %rsi     # rsi = r (7th arg on stack, rsp now points to saved regs, 8(%rsp) is first stack arg... wait)

    # Let me think about the stack layout after pushes.
    # Before pushes, rsp points to the stack frame of caller.
    # After pushing 6 registers, rsp has moved down by 48.
    # The 7th argument (r) is at rsp+48+0 = original_rsp+0.
    # After pushes, current_rsp = original_rsp - 48.
    # So original_rsp = current_rsp + 48.
    # r is at original_rsp + 0 = current_rsp + 48.
    # But wait, we also pushed rbp, so...
    # Let's just use the fact that after our 6 pushes, the 7th arg is at (%rsp+48).

    # Hmm, actually with 6 pushes of 8 bytes each, we've used 48 bytes.
    # The return address and the 7th arg are above.
    # Let me just not worry and use a simpler approach.

    # Let me restart completely with a clean approach.

    # OK here is the clean version:
    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Stack: rbp(8), rbx(8), r12(8), r13(8), r14(8), r15(8) = 48 bytes
    # 7th arg (r) is at %rsp+48

    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = s
    movq    %r8,  %rbx        # rbx = q
    movq    %r9,  %rbp        # rbp = p
    movq    48(%rsp), %r14   # Oops, r14 is already A. Let me use another reg.

    # Let me use:
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = s
    # rbx = q
    # rbp = p
    # And load r into a different register. I'll use %rsi for r.
    # Wait, %rsi is caller-saved so I can use it freely.
    movq    48(%rsp), %rsi    # rsi = r

    # Phase 1: zero s[0..m-1]
    # s is in r15, m is in r12
    movq    $0, %rcx          # loop counter
1:
    cmpq    %rcx, %r12
    je      2f
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r15,%rcx,8)
    incq    %rcx
    jmp     1b
2:
    # Phase 2: for each row i in 0..n-1
    # q[i] = sum_j A[i*m+j] * p[j]
    # s[j] += r[i] * A[i*m+j]

    # We can vectorize the inner loop. Let's process 2 doubles at a time with SSE2.
    # For each i:
    #   load r[i] into xmm0
    #   q_i = 0
    #   for j = 0 to m-1:
    #       a = A[i*m+j]
    #       s[j] += r_i * a
    #       q_i += a * p[j]
    #   q[i] = q_i

    # Let's use a scalar approach first for correctness, then consider vectorization.
    # Actually, let's just do it simply with SSE2 for pairs.

    movq    $0, %rcx          # i = 0
3:
    cmpq    %rcx, %r13
    je      4f                # done with all rows

    # Load r[i]
    movsd   (%rsi,%rcx,8), %xmm0   # xmm0 = r[i]
    movsd   %xmm0, %xmm1            # save a copy for later (or reload)

    # Initialize q_i accumulator
    xorpd   %xmm2, %xmm2            # xmm2 = 0.0 (q_i accumulator)

    # Inner loop over j
    movq    $0, %rdx              # j = 0
    # A_base = r14 + i*m*8
    leaq    (%r14,%rcx,8), %rax    # this gives A + i*8, but we need A + i*m*8
    # Hmm, m*8*i. Let me compute differently.
    # A[i*m+j] is at A + (i*m+j)*8 = A + i*m*8 + j*8
    # We can use: base_A_row = r14 + rcx*r12*8. But rcx*r12*8 requires mul.
    # Let's use imul or just lea with scaling... but r12 is not a constant.
    # We'll compute row_offset = i * m * 8 using imulq.

    # For each i, compute the base address of row i
    movq    %rcx, %rax
    imulq   %r12, %rax              # rax = i * m
    leaq    (%r14,%rax,8), %rax     # rax = A + i*m*8 = pointer to start of row i

    movq    $0, %rdx                # j = 0
5:
    cmpq    %rdx, %r12
    je      6f

    # Load A[i*m+j]
    movsd   (%rax,%rdx,8), %xmm3   # xmm3 = A[i*m+j]

    # s[j] += r[i] * A[i*m+j]
    # r[i] is in xmm0
    mulsd   %xmm3, %xmm0            # xmm0 = r[i] * A[i*m+j]  (oops, this overwrites r[i])
    # Need to save r[i] or reload. Let me reload.

    # Let me restructure:
    # Load A into xmm3
    # Compute r_i * a and add to s[j]
    # Compute a * p[j] and add to q_i

    # Reload r[i]
    # Actually, let's keep r[i] in a register that we don't overwrite.
    # Let me use xmm0 for r[i] and reload when needed.

    # For this iteration:
    # xmm3 = A[i*m+j]
    # xmm0 = r[i] (preserved)
    # xmm2 = q_i accumulator

    # s[j] += r[i] * A[i*m+j]
    movsd   (%r15,%rdx,8), %xmm4    # xmm4 = s[j]
    mulsd   %xmm3, %xmm0            # This clobbers xmm0! Bad.

    # I need to not clobber xmm0. Let me use a different approach.
    # Load r[i] each time, or save it.

    # Let me just reload r[i] each inner iteration for simplicity.
    # Or better, keep it in xmm0 and use xmm0 only for multiplication with a temp.

    # Revised:
    # xmm0 = r[i] (constant during inner loop)
    # For each j:
    #   xmm3 = A[i*m+j]
    #   xmm5 = r[i] * xmm3  -> use mulsd xmm3, xmm0? No, mulsd src,dst means dst=dst*src
    #   Actually: mulsd %xmm0, %xmm3 gives xmm3 = xmm3 * xmm0 = A*r_i. Good, xmm0 preserved.
    #   s[j] += xmm3
    #   xmm6 = p[j]
    #   xmm7 = xmm3 * xmm6? No, we need A*p[j], not r_i*A*p[j].
    #   Wait: q_i += A[i*m+j] * p[j]. So we need A * p[j], not (r_i*A)*p[j].
    #   So: xmm6 = p[j], then mulsd %xmm3_old... but we already have xmm3 = r_i*A.
    #   We need A separately. Let me keep A in another register.

    # Let me use:
    # xmm3 = A[i*m+j]
    # xmm0 = r[i]
    # Compute: xmm5 = xmm0 * xmm3 (r_i * A)
    #   s[j] += xmm5
    # Compute: xmm6 = p[j]
    #   xmm7 = xmm3 * xmm6 (A * p[j])
    #   q_i += xmm7

    # OK let me just write it out with enough XMM regs.

    # Restart inner loop body:
    # xmm0 = r[i] (set before inner loop)
    # xmm2 = q_i accumulator
    # For j:
    #   xmm3 = A[row + j]
    #   xmm4 = s[j]
    #   xmm5 = xmm3 * xmm0       (r_i * A)
    #   xmm4 = xmm4 + xmm5
    #   s[j] = xmm4
    #   xmm6 = p[j]
    #   xmm7 = xmm3 * xmm6       (A * p[j])
    #   xmm2 = xmm2 + xmm7

    # We have xmm0-xmm7, that's 8 registers, enough.

    # Let me redo the whole function cleanly now.

    # I'll scrap the above and write from scratch.

    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Args: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+48]=r
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # s
    movq    %r8,  %rbx        # q
    movq    %r9,  %rbp        # p
    movq    48(%rsp), %rsi    # r

    # Zero s[0..m-1]
    xorq    %rcx, %rcx
1:
    cmpq    %rcx, %r12
    je      2f
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r15,%rcx,8)
    incq    %rcx
    jmp     1b
2:

    # Main loop over i = 0..n-1
    xorq    %rcx, %rcx        # i = 0
3:
    cmpq    %rcx, %r13
    je      5f

    # r_i = r[i]
    movsd   (%rsi,%rcx,8), %xmm0

    # Compute base of row i in A
    movq    %rcx, %rax
    imulq   %r12, %rax        # rax = i * m
    leaq    (%r14,%rax,8), %rax  # rax = &A[i*m]

    # q_i accumulator
    xorpd   %xmm1, %xmm1

    # Inner loop j = 0..m-1
    xorq    %rdx, %rdx
4:
    cmpq    %rdx, %r12
    je      4a

    # Load A[i*m + j]
    movsd   (%rax,%rdx,8), %xmm2    # xmm2 = A

    # s[j] += r_i * A
    movsd   (%r15,%rdx,8), %xmm3    # xmm3 = s[j]
    mulsd   %xmm2, %xmm0            # BAD: clobbers xmm0
    # I keep making this mistake. Let me use:
    # mulsd %xmm0, %xmm2  -> xmm2 = xmm2 * xmm0 = A * r_i. xmm0 preserved.
    # But I already loaded into xmm2. Let me reload or restructure.

    # Let me do:
    # xmm2 = A (loaded)
    # xmm3 = s[j] (loaded)
    # xmm4 = r_i * A:  mulsd %xmm2, %xmm0 won't work because it clobbers xmm0.
    # Instead: 
    #   movsd %xmm0, %xmm4  (copy r_i)
    #   mulsd %xmm2, %xmm4  (xmm4 = r_i * A)
    #   addsd %xmm4, %xmm3  (xmm3 = s[j] + r_i*A)
    #   movsd %xmm3, (%r15,%rdx,8)

    #   xmm5 = p[j]
    #   mulsd %xmm5, %xmm2  (xmm2 = A * p[j])  -- wait, xmm2 is still A? 
    #   After the above, xmm2 is still A (we only used xmm4 and xmm3). Yes!
    #   So: mulsd %xmm5, %xmm2 gives xmm2 = A * p[j]
    #   addsd %xmm2, %xmm1  (xmm1 = q_i + A*p[j])

    # Let me verify register usage:
    # xmm0 = r_i (preserved throughout)
    # xmm1 = q_i accumulator
    # xmm2 = A
    # xmm3 = s[j] (temporary)
    # xmm4 = r_i * A (temporary)
    # xmm5 = p[j]

    # This works!

    movsd   (%r15,%rdx,8), %xmm3
    movsd   %xmm0, %xmm4
    mulsd   %xmm2, %xmm4        # xmm4 = r_i * A
    addsd   %xmm4, %xmm3        # xmm3 = s[j] + r_i*A
    movsd   %xmm3, (%r15,%rdx,8)

    movsd   (%rbp,%rdx,8), %xmm5  # xmm5 = p[j]
    mulsd   %xmm5, %xmm2        # xmm2 = A * p[j]
    addsd   %xmm2, %xmm1        # xmm1 = q_i + A*p[j]

    incq    %rdx
    jmp     4b
4a:
    # Store q[i]
    movsd   %xmm1, (%rbx,%rcx,8)

    incq    %rcx
    jmp     3b
5:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg

Wait, I have duplicate code in my thinking. Let me write the final clean version.


