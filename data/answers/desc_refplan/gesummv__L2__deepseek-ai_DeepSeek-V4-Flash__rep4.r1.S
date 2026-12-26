.globl gesummv
gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # Compute 8*n for row stride in bytes
    movq %rdi, %r10          # r10 = n
    shlq $3, %r10            # r10 = n * 8

    # Number of vectorized columns: n & ~3
    movq %rdi, %rax
    andq $-4, %rax           # rax = (n / 4) * 4

    # Outer loop over rows
    xorl %r11d, %r11d        # i = 0
.Lrow_loop:
    cmpq %rdi, %r11
    jae .Ldone

    # Zero accumulators for A and B
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # Vector part: j = 0 to rax, step 4
    xorl %r8d, %r8d          # use r8 as j (caller-saved, will restore later)
    # Save x pointer since we'll clobber r8
    movq %r8, %r9            # r9 = x (we'll use r9 for x temporarily? No, r9 is y. Better save x elsewhere.)
    # Actually, we need x and y. Let's use r8 for j and keep x in a different way.
    # We can use r8 for j and keep x pointer in r10? No, r10 is stride.
    # Let's instead use r8 as j and save x pointer to stack? That's too complex.
    # Better: use r8 for j and keep x pointer in rdi? No, rdi is n.
    
    # Cleaner approach: use r8 as j, but we need x later. So we'll save x in r11's old slot? No.
    # Actually, we can just swap: use r8 for j, and use r11 for i. We'll save x in r9? But r9 is y.
    # We'll just recompute x pointer from its base? No, it's a parameter.
    
    # The cleanest is to use caller-saved only: we can use r8, r9, r10, r11 all freely.
    # But we need x and y pointers. Let's save them on the stack (but we don't want stack usage).
    # Actually, we can use r8 for j, and we'll keep x in r11? No, r11 is i.
    # Let's rearrange:
    # r8 = x (save it), r9 = y (save it), and use r11 = i, r10 = stride, rax = vector count.
    # For j, we can use rdi? But rdi is n. We'll copy n to another reg first.

    # Let's just rewrite cleanly with all caller-saved:

    # Registers:
    # rdi = n (but we'll move n to r11 later? No, r11 is i)
    # Let's just use:
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y (all as given)
    # r10 = stride, rax = vector count, r11 = i
    # For j, we'll use rdi? But rdi is n. We'll move n to another reg first.

    # Save original n somewhere: put n in r10 as stride? We already have stride in r10.
    # Let's just do: movq %rdi, %r9? No, r9 is y.
    # Simpler: push/pop the registers we need to clobber. But the feedback says we must preserve callee-saved, but we can use caller-saved freely without saving.

    # Let's just use r8 for j. Since x pointer is in r8, we'll save x pointer to another caller-saved reg, e.g., use r11i? No, r11 is i.
    # We can use rdi? rdi is n, but we can copy n to r10 (stride) and then use rdi as scratch.
    # But rdx is B, rcx is tmp, rsi is A. We can use rdi as j.

    # Plan:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # r10 = stride, rax = vector count, r11 = i, rdi will be used as j.

    # Copy n to another reg? We need n for the scalar loop bound. We'll keep n in r9? No, r9 is y.
    # Actually, we can keep n in r10? r10 is stride. Let's copy n to r10 as stride, and then we need n again for bounds.
    # We can use rax as vector count and rdi as j, but we need n for bounds. We'll keep n in r8? No, r8 is x.
    # Let's just use r8 as j and save x pointer to stack? That's acceptable.

    # Simplest: Push r12 and r13 (callee-saved) at the start, pop them at the end. That's allowed.
    # The previous error was using them without saving. So we'll just push/pop them.

    # I'll rewrite with push/pop of r12 and r13.

    pushq %r12
    pushq %r13

    # Now we can use r12 and r13 freely.

    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # Compute 8*n for row stride in bytes
    movq %rdi, %r10          # r10 = n
    shlq $3, %r10            # r10 = n * 8

    # Number of vectorized columns: n & ~3
    movq %rdi, %rax
    andq $-4, %rax           # rax = (n / 4) * 4

    # Outer loop over rows
    xorl %r11d, %r11d        # i = 0
.Lrow_loop:
    cmpq %rdi, %r11
    jae .Ldone

    # Zero accumulators for A and B
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # Vector part: j = 0 to rax, step 4
    xorl %r12d, %r12d        # j = 0
.Lvector_loop:
    cmpq %rax, %r12
    jae .Lvector_done

    # Load x[j..j+3]
    vmovupd (%r8,%r12,8), %ymm4

    # A[i][j..j+3] * x
    vmovupd (%rsi,%r12,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # B[i][j..j+3] * x
    vmovupd (%rdx,%r12,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    addq $4, %r12
    jmp .Lvector_loop

.Lvector_done:
    # Horizontal add for ymm2 (A) and ymm3 (B)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2   # xmm2 = A_scalar

    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3   # xmm3 = B_scalar

    # Scalar tail: process remaining columns
.Lscalar_loop:
    cmpq %rdi, %r12
    jae .Lscalar_done

    movq %r12, %r13
    shlq $3, %r13            # offset = 8*j
    movsd (%r8,%r13), %xmm4   # x[j]

    # A[i][j] * x[j]
    movsd (%rsi,%r13), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2

    # B[i][j] * x[j]
    movsd (%rdx,%r13), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3

    incq %r12
    jmp .Lscalar_loop

.Lscalar_done:
    # Write tmp[i] = A_scalar
    movq %r11, %r13
    shlq $3, %r13            # offset = 8*i
    movsd %xmm2, (%rcx,%r13)

    # y[i] = alpha * A_scalar + beta * B_scalar
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r9,%r13)

    # Advance row pointers for A and B by stride 8*n
    addq %r10, %rsi
    addq %r10, %rdx

    incq %r11
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r13
    popq %r12
    ret

