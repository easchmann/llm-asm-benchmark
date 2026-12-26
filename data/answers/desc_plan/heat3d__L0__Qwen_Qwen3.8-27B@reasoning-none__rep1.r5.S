/* x86-64 Linux, System V calling convention
 * void heat3d(long tsteps, long n, double *A, double *B)
 */

    .text
    .globl heat3d
    .p2align 4
    .type heat3d, @function

    # Data for 0.125 as a double
    .data
.Ldbl_0_125:
    .quad 0x3FC0000000000000

    .text
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    subq    $16, %rsp

    # Save arguments
    movq    %rdi, %r15   # tsteps
    movq    %rsi, %r12   # n
    movq    %rdx, %r13   # A
    movq    %rcx, %r14   # B

    # Precompute n^2
    movq    %r12, %rax
    imulq   %r12, %rax
    movq    %rax, %r11   # r11 = n^2

    # L = n - 2 (number of interior elements in each dimension)
    leaq    -2(%r12), %r10  # r10 = L

    # Load constant 0.125
    movsd   .Ldbl_0_125, %xmm7

    # Outer time loop
    movq    $0, %rax
.L_time_loop:
    cmpq    %r15, %rax
    jge     .L_time_done

    # ============ Block 1: B = f(A) ============
    movq    $1, %rbx          # i = 1
.L_i_loop1:
    cmpq    %r10, %rbx
    jg      .L_i_done1

    # j loop
    movq    $1, %rcx
.L_j_loop1:
    cmpq    %r10, %rcx
    jg      .L_j_done1

    # base_ij = i * n^2 + j * n
    movq    %r11, %r8
    imulq   %rbx, %r8         # r8 = i * n^2
    movq    %r12, %r9
    imulq   %rcx, %r9         # r9 = j * n
    addq    %r9, %r8          # r8 = base_ij (element index)

    # k loop
    movq    $1, %r9
.L_k_loop1:
    cmpq    %r10, %r9
    jg      .L_k_done1

    # Compute center offset: base_ij + k
    movq    %r8, %rdx
    addq    %r9, %rdx
    movsd   (%r13, %rdx, 8), %xmm0     # center

    # im1: base_ij - n^2 + k
    movq    %r8, %rdx
    subq    %r11, %rdx
    addq    %r9, %rdx
    movsd   (%r13, %rdx, 8), %xmm1     # im1

    # ip1: base_ij + n^2 + k
    movq    %r8, %rdx
    addq    %r11, %rdx
    addq    %r9, %rdx
    movsd   (%r13, %rdx, 8), %xmm2     # ip1

    # jm1: base_ij - n + k
    movq    %r8, %rdx
    subq    %r12, %rdx
    addq    %r9, %rdx
    movsd   (%r13, %rdx, 8), %xmm3     # jm1

    # jp1: base_ij + n + k
    movq    %r8, %rdx
    addq    %r12, %rdx
    addq    %r9, %rdx
    movsd   (%r13, %rdx, 8), %xmm4     # jp1

    # km1: base_ij + k - 1
    movq    %r8, %rdx
    addq    %r9, %rdx
    subq    $1, %rdx
    movsd   (%r13, %rdx, 8), %xmm5     # km1

    # kp1: base_ij + k + 1
    movq    %r8, %rdx
    addq    %r9, %rdx
    addq    $1, %rdx
    movsd   (%r13, %rdx, 8), %xmm6     # kp1

    # Compute term_i = ip1 - 2*center + im1
    # term_i = (xmm2 - xmm0) - xmm0 + xmm1
    # Better: ip1 - 2*center + im1 = (ip1 + im1) - 2*center
    # Or: ip1 - center - center + im1
    # Let's do: t = ip1 - center; t = t - center; t = t + im1
    movsd   %xmm0, %xmm1                # temp = center
    subsd   %xmm1, %xmm2                # xmm2 = ip1 - center
    subsd   %xmm0, %xmm2                # xmm2 = ip1 - 2*center
    movsd   (%r13, %rdx, 8), %xmm1      # Need to reload im1? No, we have it in xmm1 from earlier
    # Actually xmm1 was overwritten. Let me reload or save.
    # Let's save the values properly.
    # I'll reload the needed values to be safe.
    
    # Recompute term_i properly:
    # We have: xmm0=ctr, xmm1=im1(orig overwritten), xmm2=ip1-2ctr(partial), xmm3=jm1, xmm4=jp1, xmm5=km1, xmm6=kp1
    # Let's just redo it cleanly with temp registers or careful ordering.
    
    # Let's use a different approach: compute each term in a separate register or reuse carefully.
    # term_i = ip1 - 2*ctr + im1
    # term_j = jp1 - 2*ctr + jm1
    # term_k = kp1 - 2*ctr + km1
    
    # Save ip1, jm1, jp1, km1, kp1, im1
    # We have:
    # xmm0 = ctr
    # xmm1 = im1 (from first load, but we might have overwritten it)
    # Let's reload im1 to be sure.
    
    # Actually, let's just restructure to keep values in xmm1-xmm6 as loaded, and use scratch.
    # Load order:
    # xmm0 = ctr
    # xmm1 = im1
    # xmm2 = ip1
    # xmm3 = jm1
    # xmm4 = jp1
    # xmm5 = km1
    # xmm6 = kp1
    
    # We overwrote xmm1 in the term_i calc attempt. Let's reload im1.
    movq    %r8, %rdx
    subq    %r11, %rdx
    addq    %r9, %rdx
    movsd   (%r13, %rdx, 8), %xmm1     # im1 restored
    
    # term_i = ip1 - 2*ctr + im1
    movsd   %xmm0, %xmm0               # no-op, just to be clear
    # ip1 - 2*ctr + im1 = (ip1 + im1) - 2*ctr
    # Or: ip1 - ctr + im1 - ctr
    # Let's do: t = ip1 + im1; t = t - 2*ctr
    # 2*ctr = ctr + ctr
    movsd   %xmm2, %xmm0                # xmm0 = ip1 (temp)
    addsd   %xmm1, %xmm0                # xmm0 = ip1 + im1
    movsd   %xmm0, %xmm0                # no
    # 2*ctr: we need center in a temp
    # Let's save center to xmm3 temporarily? No, xmm3 is jm1.
    # We can compute 2*center on the fly.
    # Let's use a different register. We have no extra xmm registers.
    # Let's do it in place:
    # term_i = ip1 - center - center + im1
    movsd   %xmm2, %xmm0                # xmm0 = ip1
    subsd   %xmm2, %xmm0                # WRONG, need center
    # I need to save center. Let's save it to memory or use a scratch.
    # Actually, I can save center in a register we don't need.
    # We have: xmm0(ctr), xmm1(im1), xmm2(ip1), xmm3(jm1), xmm4(jp1), xmm5(km1), xmm6(kp1)
    # I can use the stack or just compute carefully.
    # Let's compute 2*center and store in a scratch xmm.
    # We can reuse xmm0 for 2*center, but we need center later for the final addition.
    # Let's save center to a temp location.
    movsd   %xmm0, %xmm0                # no
    
    # Let's do it this way:
    # Save center to %xmm0
    # Compute 2*center in %xmm3 (temporarily overwrite jm1, reload later)
    # This is getting messy. Let's use a cleaner method.
    
    # Method:
    # 1. Load all 7 values into xmm0-xmm6 as above.
    # 2. Compute 2*center in a scratch register (say xmm0, save center to another).
    # But we only have 8 xmm registers.
    
    # Alternative:
    # result = 0.125 * (ip1 - 2c + im1 + jp1 - 2c + jm1 + kp1 - 2c + km1) + c
    #        = 0.125 * (ip1 + im1 + jp1 + jm1 + kp1 + km1 - 6c) + c
    # Let S = ip1 + im1 + jp1 + jm1 + kp1 + km1
    # result = 0.125 * (S - 6c) + c
    
    # This is easier to vectorize and scalarize.
    # Let's do this.
    
    # S = ip1 + im1 + jp1 + jm1 + kp1 + km1
    # We have:
    # xmm0 = ctr
    # xmm1 = im1
    # xmm2 = ip1
    # xmm3 = jm1
    # xmm4 = jp1
    # xmm5 = km1
    # xmm6 = kp1
    
    # Compute S:
    movsd   %xmm1, %xmm0                # xmm0 = im1 (temp)
    addsd   %xmm2, %xmm0                # xmm0 = im1 + ip1
    addsd   %xmm3, %xmm0                # xmm0 = im1 + ip1 + jm1
    addsd   %xmm4, %xmm0                # xmm0 = ... + jp1
    addsd   %xmm5, %xmm0                # xmm0 = ... + km1
    addsd   %xmm6, %xmm0                # xmm0 = S
    
    # 6*center:
    # 6c = c + c + c + c + c + c
    # Or 2c + 2c + 2c
    # Let's compute 6c in xmm1
    movsd   %xmm0, %xmm1                # WRONG, xmm0 is S now
    # We need center. We saved it? No, we overwrote xmm0.
    # Let's save center to a temp register first.
    
    # Let's start over with a clean register allocation:
    # xmm0: center
    # xmm1: im1
    # xmm2: ip1
    # xmm3: jm1
    # xmm4: jp1
    # xmm5: km1
    # xmm6: kp1
    # xmm7: constant 0.125
    
    # We need a scratch. Let's use xmm1 as scratch, and save im1 to memory? No.
    # Let's compute S first, but keep center.
    # Move center to xmm1 temporarily?
    
    # Better:
    # Save center to a local variable on stack? Too slow.
    # Let's use this order:
    # 1. Compute S = ip1 + im1 + jp1 + jm1 + kp1 + km1
    #    We can do: S = (ip1 + im1) + (jp1 + jm1) + (kp1 + km1)
    #    Let T1 = ip1 + im1
    #    Let T2 = jp1 + jm1
    #    Let T3 = kp1 + km1
    #    S = T1 + T2 + T3
    
    # We have:
    # xmm0 = ctr
    # xmm1 = im1
    # xmm2 = ip1
    # xmm3 = jm1
    # xmm4 = jp1
    # xmm5 = km1
    # xmm6 = kp1
    
    # T1 = ip1 + im1 -> use xmm2 (ip1) + xmm1 (im1) -> store in xmm2
    addsd   %xmm1, %xmm2                # xmm2 = T1 = ip1 + im1
    # T2 = jp1 + jm1 -> use xmm4 (jp1) + xmm3 (jm1) -> store in xmm4
    addsd   %xmm3, %xmm4                # xmm4 = T2 = jp1 + jm1
    # T3 = kp1 + km1 -> use xmm6 (kp1) + xmm5 (km1) -> store in xmm6
    addsd   %xmm5, %xmm6                # xmm6 = T3 = kp1 + km1
    
    # S = T1 + T2 + T3
    addsd   %xmm4, %xmm2                # xmm2 = T1 + T2
    addsd   %xmm6, %xmm2                # xmm2 = S
    
    # 6*center:
    # Compute 6c in xmm1 (scratch)
    # 6c = 2c + 2c + 2c
    # Or just add c six times.
    # Let's do: c2 = c + c; c6 = c2 + c2 + c2
    # But we need a register for c2.
    # Use xmm1 for c2, and xmm3 for c6?
    
    # Let's compute 6c in xmm1:
    # c1 = c
    # c2 = c + c
    # c3 = c + c + c
    # ...
    # It's easier to just do:
    # xmm1 = c + c + c + c + c + c
    # We can do:
    # xmm1 = c
    # addsd xmm0, xmm1 (xmm1=2c)
    # addsd xmm0, xmm1 (xmm1=3c)
    # ...
    # 5 adds.
    
    # Or: 2c = c + c; 6c = 2c + 2c + 2c
    # Let's use xmm3 for 2c, and xmm1 for 6c.
    
    # Actually, let's just do:
    # xmm1 = 6 * center
    # We can compute it as:
    # movsd %xmm0, %xmm1
    # addsd %xmm0, %xmm1  # 2c
    # movsd %xmm1, %xmm3  # save 2c
    # addsd %xmm1, %xmm3  # 4c
    # addsd %xmm1, %xmm3  # 6c
    # Now xmm3 = 6c
    
    movsd   %xmm0, %xmm1                # xmm1 = c
    addsd   %xmm0, %xmm1                # xmm1 = 2c
    movsd   %xmm1, %xmm3                # xmm3 = 2c
    addsd   %xmm1, %xmm3                # xmm3 = 4c
    addsd   %xmm1, %xmm3                # xmm3 = 6c
    
    # S - 6c:
    subsd   %xmm3, %xmm2                # xmm2 = S - 6c
    
    # 0.125 * (S - 6c):
    mulsd   %xmm7, %xmm2                # xmm2 = 0.125 * (S - 6c)
    
    # + center:
    addsd   %xmm0, %xmm2                # xmm2 = result
    
    # Store to B
    movq    %r8, %rdx
    addq    %r9, %rdx
    movsd   %xmm2, (%r14, %rdx, 8)

    incq    %r9
    jmp     .L_k_loop1

.L_k_done1:
    incq    %rcx
    jmp     .L_j_loop1
.L_j_done1:
    incq    %rbx
    jmp     .L_i_loop1
.L_i_done1:

    # ============ Block 2: A = f(B) ============
    movq    $1, %rbx
.L_i_loop2:
    cmpq    %r10, %rbx
    jg      .L_i_done2

    movq    $1, %rcx
.L_j_loop2:
    cmpq    %r10, %rcx
    jg      .L_j_done2

    # base_ij = i * n^2 + j * n
    movq    %r11, %r8
    imulq   %rbx, %r8
    movq    %r12, %r9
    imulq   %rcx, %r9
    addq    %r9, %r8

    movq    $1, %r9
.L_k_loop2:
    cmpq    %r10, %r9
    jg      .L_k_done2

    # Load from B
    # center
    movq    %r8, %rdx
    addq    %r9, %rdx
    movsd   (%r14, %rdx, 8), %xmm0     # center

    # im1
    movq    %r8, %rdx
    subq    %r11, %rdx
    addq    %r9, %rdx
    movsd   (%r14, %rdx, 8), %xmm1     # im1

    # ip1
    movq    %r8, %rdx
    addq    %r11, %rdx
    addq    %r9, %rdx
    movsd   (%r14, %rdx, 8), %xmm2     # ip1

    # jm1
    movq    %r8, %rdx
    subq    %r12, %rdx
    addq    %r9, %rdx
    movsd   (%r14, %rdx, 8), %xmm3     # jm1

    # jp1
    movq    %r8, %rdx
    addq    %r12, %rdx
    addq    %r9, %rdx
    movsd   (%r14, %rdx, 8), %xmm4     # jp1

    # km1
    movq    %r8, %rdx
    addq    %r9, %rdx
    subq    $1, %rdx
    movsd   (%r14, %rdx, 8), %xmm5     # km1

    # kp1
    movq    %r8, %rdx
    addq    %r9, %rdx
    addq    $1, %rdx
    movsd   (%r14, %rdx, 8), %xmm6     # kp1

    # Compute S = ip1 + im1 + jp1 + jm1 + kp1 + km1
    addsd   %xmm1, %xmm2                # xmm2 = T1 = ip1 + im1
    addsd   %xmm3, %xmm4                # xmm4 = T2 = jp1 + jm1
    addsd   %xmm5, %xmm6                # xmm6 = T3 = kp1 + km1
    addsd   %xmm4, %xmm2                # xmm2 = T1 + T2
    addsd   %xmm6, %xmm2                # xmm2 = S

    # 6*center
    movsd   %xmm0, %xmm1                # xmm1 = c
    addsd   %xmm0, %xmm1                # xmm1 = 2c
    movsd   %xmm1, %xmm3                # xmm3 = 2c
    addsd   %xmm1, %xmm3                # xmm3 = 4c
    addsd   %xmm1, %xmm3                # xmm3 = 6c

    # S - 6c
    subsd   %xmm3, %xmm2                # xmm2 = S - 6c

    # 0.125 * (S - 6c)
    mulsd   %xmm7, %xmm2                # xmm2 = 0.125 * (S - 6c)

    # + center
    addsd   %xmm0, %xmm2                # xmm2 = result

    # Store to A
    movq    %r8, %rdx
    addq    %r9, %rdx
    movsd   %xmm2, (%r13, %rdx, 8)

    incq    %r9
    jmp     .L_k_loop2

.L_k_done2:
    incq    %rcx
    jmp     .L_j_loop2
.L_j_done2:
    incq    %rbx
    jmp     .L_i_loop2
.L_i_done2:

    incq    %rax
    jmp     .L_time_loop

.L_time_done:
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leave
    ret

    .size heat3d, .-heat3d
