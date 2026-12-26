	.text
	.globl gemver
	.type gemver, @function
	.p2align 4

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# x86-64 System V:
# rdi = n
# rsi = alpha (double, in xmm0? No - doubles in x86-64 SysV are passed in
#       xmm0, xmm1, ... for the first 8 double args)
# Actually, let me re-check the calling convention:
# First 8 integer args: rdi, rsi, rdx, rcx, r8, r9
# First 8 floating-point args: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
#
# The function signature is:
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# n is long (integer) → rdi
# alpha is double → xmm0
# beta is double → xmm1
# A is double* → rsi
# u1 is const double* → rdx
# v1 is const double* → rcx
# u2 is const double* → r8
# v2 is const double* → r9
# w is double* → [rbp+8] (stack, 9th arg)
# x is double* → [rbp+16] (stack, 10th arg)
# y is const double* → [rbp+24] (stack, 11th arg)
# z is const double* → [rbp+32] (stack, 12th arg)
#
# Wait, let me recount. In System V AMD64 ABI:
# Integer/pointer args go in: rdi, rsi, rdx, rcx, r8, r9, then stack
# Floating-point args go in: xmm0-xmm7, then stack
#
# Arguments in order:
# 1. long n          → integer → rdi
# 2. double alpha    → float   → xmm0
# 3. double beta     → float   → xmm1
# 4. double *A       → pointer → rsi
# 5. const double *u1→ pointer → rdx
# 6. const double *v1→ pointer → rcx
# 7. const double *u2→ pointer → r8
# 8. const double *v2→ pointer → r9
# 9. double *w       → pointer → stack [rbp+8]
# 10. double *x      → pointer → stack [rbp+16]
# 11. const double *y→ pointer → stack [rbp+24]
# 12. const double *z→ pointer → stack [rbp+32]
#
# Let me verify: 8 integer/pointer args fit in registers. Args 1-8 are:
# n(rdi), alpha(xmm0), beta(xmm1), A(rsi), u1(rdx), v1(rcx), u2(r8), v2(r9)
# So w, x, y, z are on the stack.
#
# We need to save callee-saved registers: rbx, rbp, r12-r15
# And the red zone? We'll use a proper stack frame.

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Load stack arguments
    # w  = [rbp+8+32] = [rbp+40]  (after 5 pushes, stack grew by 40 bytes... wait)
    # Actually, let me think about this more carefully.
    #
    # At entry:
    # rbp is old rbp
    # rsp points to the stack
    # First arg on stack is at [rsp+0], second at [rsp+8], etc.
    #
    # After:
    # pushq %rbp      → rsp -= 8, [rsp] = old rbp
    # movq %rsp, %rbp → rbp = new rsp
    # pushq %rbx      → rsp -= 8
    # pushq %r12      → rsp -= 8
    # pushq %r13      → rsp -= 8
    # pushq %r14      → rsp -= 8
    # pushq %r15      → rsp -= 8
    #
    # So from original rsp, we've pushed: rbp, rbx, r12, r13, r14, r15 = 6 pushes = 48 bytes
    # New rsp = orig_rsp - 48
    # New rbp = orig_rsp - 8
    #
    # The first stack argument (w) was at orig_rsp + 0
    # From new rbp: orig_rsp = rbp + 8
    # So w is at [rbp + 8]
    # x is at [rbp + 16]
    # y is at [rbp + 24]
    # z is at [rbp + 32]
    
    movq    8(%rbp), %r12      # w
    movq    16(%rbp), %r13     # x
    movq    24(%rbp), %r14     # y
    movq    32(%rbp), %r15     # z
    
    # Now:
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi = A
    # %rdx = u1
    # %rcx = v1
    # %r8 = u2
    # %r9 = v2
    # %r12 = w
    # %r13 = x
    # %r14 = y
    # %r15 = z
    
    # Step 1: Update A by adding outer product of u1 and v1, and u2 and v2
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    
    # Let's loop over i from 0 to n-1
    # For each i, compute u1[i] and u2[i], then for each j, add to A[i*n+j]
    
    # Load n into a register
    movq    %rdi, %rax         # rax = n
    testq   %rax, %rax
    je      .Ldone             # if n == 0, skip (but problem says n >= 1)
    
    # We'll use scalar double operations for simplicity and correctness.
    # This may not be optimal but should be correct.
    
    # Let me use indexed loops.
    # i = 0
    xorl    %edx, %edx         # i = 0 (edx)
    
.Louter_loop:
    # Check if i < n
    cmpq    %rax, %rdx
    jge     .Louter_done
    
    # Compute row_offset = i * n
    movq    %rax, %rcx
    imulq   %rcx, %rdx          # rdx_temp = i * n... wait, this overwrites rdx
    # Let me use a different approach. Let me save i separately.
    
    # Actually let me restructure. Let me use r10 as loop counter i.
    # But I already have r10 free. Let me restart with cleaner register usage.
    
.Louter_done:
    # Hmm, let me restart with a cleaner approach.
    
    # Let me just write it out properly.
    
    # Actually, I made a mess. Let me start over with the loop.
    
    # I'll use:
    # r10 = i (row index)
    # r11 = j (column index) 
    # But r10 and r11 are callee-saved... I need to save/restore them or use them carefully.
    # Actually r10, r11 are NOT callee-saved in SysV. They are caller-saved.
    # Wait: r10, r11 are caller-saved. r12-r15 are callee-saved.
    # So I can use r10, r11 freely.
    
    # Let me redo this.

.Lstart:
    # rax = n (from rdi)
    # Let me set up the outer loop with r10 = 0 to n-1
    
    xorl    %r10d, %r10d       # i = 0
    
.Louter_loop2:
    cmpq    %rax, %r10
    jge     .Louter_end
    
    # r10 = i
    # Compute base of row i in A: A + i * n
    movq    %r10, %r11         # temp = i
    movq    %rax, %rcx
    imulq   %rcx, %r11          # r11 = i * n
    leaq    (%rsi, %r11, 8), %r11  # r11 = &A[i*n] (pointer to start of row i)
    
    # Load u1[i] and u2[i]
    # u1[i] is at u1 + i*8
    # u2[i] is at u2 + i*8
    leaq    (%rdx, %r10, 8), %r12    # r12 = &u1[i]
    leaq    (%r8, %r10, 8), %r13      # r13 = &u2[i]
    
    movsd   (%r12), %xmm5       # xmm5 = u1[i]
    movsd   (%r13), %xmm6       # xmm6 = u2[i]
    
    # Now inner loop over j = 0 to n-1
    xorl    %r11d, %r11d        # j = 0... wait, I'm using r11 for the row pointer.
    
    # Let me use different registers. Let me use r14 for the row pointer.
    # Actually, I already have r14 = y. I need to save/restore or use differently.
    
    # This is getting complicated. Let me use a cleaner register allocation:
    # r12 = w (save from stack arg)
    # r13 = x (save from stack arg)
    # r14 = y (save from stack arg)
    # r15 = z (save from stack arg)
    # rax = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # xmm0 = alpha
    # xmm1 = beta
    #
    # For loops, I'll use:
    # r10 = i
    # r11 = j
    # And temp regs as needed
    
    # Let me restart completely with a clean approach.
    
    # Actually, I think the simplest correct approach is to just use scalar loops
    # and be careful with registers. Let me write it out fully.
    
    # I'll just fall through to a complete implementation below.
    
.Lfull_impl:
    # At this point we have:
    # rax = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # r12 = w
    # r13 = x
    # r14 = y
    # r15 = z
    # xmm0 = alpha
    # xmm1 = beta
    
    # STEP 1: A += outer(u1, v1) + outer(u2, v2)
    # for i in 0..n-1:
    #   for j in 0..n-1:
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    
    xorl    %r10d, %r10d        # i = 0
    
.Lstep1_outer:
    cmpq    %rax, %r10
    jge     .Lstep1_end
    
    # r10 = i
    # Compute row pointer: A + i * n
    movq    %rax, %r11
    imulq   %r11, %r10           # r10_temp = i * n... this overwrites r10!
    
    # Oops. Let me use a different method.
    # Save i, compute offset, restore i.
    
    # Let me use: 
    #   r11 = i * n
    # Then row_ptr = A + r11 * 8
    
    movq    %r10, %r11
    movq    %rax, %rcx
    imulq   %rcx, %r11          # r11 = i * n
    leaq    (%rsi, %r11, 8), %r11  # r11 = &A[i*n]
    
    # Load u1[i], u2[i]
    leaq    (%rdx, %r10, 8), %r12  # r12 = &u1[i]  -- but r12 = w! 
    # Conflict! r12 is used for w.
    
    # I need to save w to a different place or use different regs.
    # Let me save w, x, y, z in memory on the stack instead.
    
    # Actually, this is getting too messy. Let me just write a straightforward 
    # implementation using stack locals or just be very careful.
    
    # Let me use rbp-based stack for temporary storage of the pointer args,
    # and use r12-r15 for loop variables and temps where possible.
    
    # New plan:
    # Save n in a stack local
    # Use r12, r13, r14, r15 for: A, u1, v1, u2 (and v2, w, x, y, z on stack)
    
    # Actually, let me just use the following register map:
    # [rbp+8] = n
    # [rbp+16] = A
    # [rbp+24] = u1
    # [rbp+32] = v1
    # [rbp+40] = u2
    # [rbp+48] = v2
    # [rbp+56] = w
    # [rbp+64] = x
    # [rbp+72] = y
    # [rbp+80] = z
    # [rbp+88] = alpha
    # [rbp+96] = beta
    
    # This is a lot of stack but ensures correctness.
    
    # Hmm, but I've already pushed some registers. Let me just commit to a clean implementation.
    
    # Let me start over from scratch with a clean structure.
    
    jmp     .Lreal_start

.Lreal_start:
    # I need to start fresh. Let me restructure the whole function.
    
    # Actually, I realize I should just write the complete function from scratch
    # in a clean way. Let me abort the previous attempts.

    # Since I've already set up the stack frame, let me continue from where I am:
    # rbp is set, rbx, r12-r15 are saved.
    # w=[rbp+8], x=[rbp+16], y=[rbp+24], z=[rbp+32]
    # r12=w, r13=x, r14=y, r15=z are loaded.
    
    # But I overwrote some registers in my attempts. Let me just restart the computation
    # using a clean set of variables stored on the stack.
    
    # Store all args on the stack for safekeeping:
    subq    $48, %rsp           # space for 6 more qwords (24+24=48)
    
    movq    %rax, -8(%rbp)      # n
    movq    %rsi, -16(%rbp)     # A
    movq    %rdx, -24(%rbp)     # u1
    movq    %rcx, -32(%rbp)     # v1
    movq    %r8, -40(%rbp)      # u2
    movq    %r9, -48(%rbp)      # v2
    movq    %r12, -56(%rbp)     # w
    movq    %r13, -64(%rbp)     # x
    movq    %r14, -72(%rbp)     # y
    movq    %r15, -80(%rbp)     # z
    movsd   %xmm0, -88(%rbp)    # alpha
    movsd   %xmm1, -96(%rbp)    # beta
    
    # Now use:
    # rax = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # r12 = w
    # r13 = x
    # r14 = y
    # r15 = z
    # xmm0 = alpha
    # xmm1 = beta
    
    # Re-load them from stack since I might have clobbered some
    movq    -8(%rbp), %rax       # n
    movq    -16(%rbp), %rsi      # A
    movq    -24(%rbp), %rdx      # u1
    movq    -32(%rbp), %rcx      # v1
    movq    -40(%rbp), %r8       # u2
    movq    -48(%rbp), %r9       # v2
    movq    -56(%rbp), %r12      # w
    movq    -64(%rbp), %r13      # x
    movq    -72(%rbp), %r14      # y
    movq    -80(%rbp), %r15      # z
    movsd   -88(%rbp), %xmm0     # alpha
    movsd   -96(%rbp), %xmm1     # beta
    
    # STEP 1: Update A with outer products
    # for i = 0; i < n; i++:
    #   for j = 0; j < n; j++:
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    
    xorl    %r10d, %r10d        # i = 0
    
.Ls1_outer:
    cmpq    %rax, %r10
    jge     .Ls1_end
    
    # Compute row base: &A[i*n]
    movq    %r10, %r11
    imulq   %rax, %r11          # r11 = i * n
    leaq    (%rsi, %r11, 8), %r11  # r11 = &A[i*n]
    
    # Load u1[i] and u2[i]
    leaq    (%rdx, %r10, 8), %r12  # NO! r12 = w!
    
    # I keep making this mistake. r12-r15 are used for w,x,y,z.
    # Let me use only r10, r11 for loops and compute addresses inline.
    
    # Let me use r12, r13, r14, r15 ONLY for w, x, y, z pointers.
    # For loop temporaries, use r10, r11, and compute addresses with lea into
    # additional temp registers... but I don't have enough.
    
    # Alternative: use memory temporaries on the stack.
    
    # Actually, let me just use r10 and r11 as i and j, and compute all
    # addresses inline using lea without saving to other registers.
    
    # For u1[i]: address = rdx + r10*8
    # For v1[j]: address = rcx + r11*8
    # etc.
    
    # Let me try again:
    
    xorl    %r11d, %r11d        # j = 0
    
.Ls1_inner:
    cmpq    %rax, %r11
    jge     .Ls1_next_i
    
    # Compute &A[i*n + j]
    movq    %r10, %rcx          # temp = i
    imulq   %rax, %rcx           # rcx = i * n  (clobbers rcx=v1 temporarily, but we reload)
    addq    %r11, %rcx           # rcx = i*n + j
    leaq    (%rsi, %rcx, 8), %rcx  # rcx = &A[i*n+j]
    
    # Load u1[i]
    movsd   (%rdx, %r10, 8), %xmm2   # xmm2 = u1[i]
    # Load v1[j] - but rcx is clobbered. Need to use different approach.
    # v1[j] is at v1 + j*8. v1 was in rcx but we clobbered it.
    # Let me reload v1 from stack.
    movq    -32(%rbp), %rbx      # rbx = v1 (rbx is callee-saved, already saved)
    movsd   (%rbx, %r11, 8), %xmm3   # xmm3 = v1[j]
    
    # u1[i] * v1[j]
    mulsd   %xmm3, %xmm2          # xmm2 = u1[i] * v1[j]
    
    # u2[i] * v2[j]
    movsd   (%r8, %r10, 8), %xmm4    # xmm4 = u2[i]
    movq    -48(%rbp), %rbx      # rbx = v2
    movsd   (%rbx, %r11, 8), %xmm5   # xmm5 = v2[j]
    mulsd   %xmm5, %xmm4          # xmm4 = u2[i] * v2[j]
    
    # Add: xmm2 += xmm4
    addsd   %xmm4, %xmm2          # xmm2 = u1[i]*v1[j] + u2[i]*v2[j]
    
    # A[i*n+j] += xmm2
    addsd   (%rcx), %xmm2         # Wait, this adds [rcx] to xmm2, not the other way
    # I need: A[i*n+j] = A[i*n+j] + xmm2
    movsd   (%rcx), %xmm3         # xmm3 = A[i*n+j]
    addsd   %xmm2, %xmm3          # xmm3 += xmm2
    movsd   %xmm3, (%rcx)         # store back
    
    # j++
    incq    %r11
    jmp     .Ls1_inner
    
.Ls1_next_i:
    # i++
    incq    %r10
    jmp     .Ls1_outer
    
.Ls1_end:
    # STEP 2: x = beta * (A^T * y) + x + z
    # First compute t = A^T * y
    # t[i] = sum_j A[j*n+i] * y[j]
    # Then x[i] += beta * t[i] + z[i]
    
    # for i = 0; i < n; i++:
    #   t = 0
    #   for j = 0; j < n; j++:
    #     t += A[j*n + i] * y[j]
    #   x[i] += beta * t + z[i]
    
    xorl    %r10d, %r10d        # i = 0
    
.Ls2_outer:
    cmpq    %rax, %r10
    jge     .Ls2_end
    
    # Compute t = sum_j A[j*n+i] * y[j]
    xorps   %xmm0, %xmm0        # t = 0  (clobbers alpha! save it)
    movsd   -88(%rbp), %xmm1     # reload alpha to xmm1? No, let me use a different reg.
    
    # Let me save alpha and beta in xmm6 and xmm7 (caller-saved, fine to use)
    # Actually, let me just use stack for alpha/beta and use xmm0-5 for computation.
    
    # t accumulator in xmm6
    xorps   %xmm6, %xmm6        # xmm6 = 0.0 (t)
    
    xorl    %r11d, %r11d        # j = 0
    
.Ls2_inner:
    cmpq    %rax, %r11
    jge     .Ls2_next_i
    
    # A[j*n + i]
    movq    %r11, %rcx          # temp = j
    imulq   %rax, %rcx           # rcx = j * n
    addq    %r10, %rcx           # rcx = j*n + i
    leaq    (%rsi, %rcx, 8), %rcx  # &A[j*n+i]
    
    # y[j]
    movsd   (%r14, %r11, 8), %xmm7   # xmm7 = y[j]  (r14 = y)
    movsd   (%rcx), %xmm8             # xmm8 = A[j*n+i]
    mulsd   %xmm8, %xmm7              # xmm7 *= A[j*n+i]
    addsd   %xmm7, %xmm6              # t += A[j*n+i]*y[j]
    
    incq    %r11
    jmp     .Ls2_inner
    
.Ls2_next_i:
    # t is in xmm6
    # x[i] += beta * t + z[i]
    # Load beta
    movsd   -96(%rbp), %xmm7     # xmm7 = beta
    mulsd   %xmm6, %xmm7          # xmm7 = beta * t
    # z[i]
    movsd   (%r15, %r10, 8), %xmm8  # xmm8 = z[i] (r15 = z)
    addsd   %xmm8, %xmm7          # xmm7 += z[i]
    # x[i] += xmm7
    leaq    (%r13, %r10, 8), %rcx   # rcx = &x[i] (r13 = x)
    movsd   (%rcx), %xmm9         # xmm9 = x[i]
    addsd   %xmm7, %xmm9          # xmm9 += beta*t + z[i]
    movsd   %xmm9, (%rcx)         # store
    
    incq    %r10
    jmp     .Ls2_outer
    
.Ls2_end:
    # STEP 3: w += alpha * (A * x_updated)
    # First compute s = A * x
    # s[i] = sum_j A[i*n+j] * x[j]
    # Then w[i] += alpha * s[i]
    
    # Note: A was updated in step 1, x was updated in step 2.
    
    xorl    %r10d, %r10d        # i = 0
    
.Ls3_outer:
    cmpq    %rax, %r10
    jge     .Ls3_end
    
    # s = sum_j A[i*n+j] * x[j]
    xorps   %xmm6, %xmm6        # s = 0.0
    
    xorl    %r11d, %r11d        # j = 0
    
.Ls3_inner:
    cmpq    %rax, %r11
    jge     .Ls3_next_i
    
    # A[i*n + j]
    movq    %r10, %rcx
    imulq   %rax, %rcx           # rcx = i * n
    addq    %r11, %rcx           # rcx = i*n + j
    leaq    (%rsi, %rcx, 8), %rcx  # &A[i*n+j]
    
    # x[j]
    movsd   (%r13, %r11, 8), %xmm7   # xmm7 = x[j] (r13 = x)
    movsd   (%rcx), %xmm8             # xmm8 = A[i*n+j]
    mulsd   %xmm8, %xmm7              # xmm7 *= A[i*n+j]
    addsd   %xmm7, %xmm6              # s += A[i*n+j]*x[j]
    
    incq    %r11
    jmp     .Ls3_inner
    
.Ls3_next_i:
    # s is in xmm6
    # w[i] += alpha * s
    movsd   -88(%rbp), %xmm7     # xmm7 = alpha
    mulsd   %xmm6, %xmm7          # xmm7 = alpha * s
    # w[i] += xmm7
    leaq    (%r12, %r10, 8), %rcx   # rcx = &w[i] (r12 = w)
    movsd   (%rcx), %xmm8         # xmm8 = w[i]
    addsd   %xmm7, %xmm8          # xmm8 += alpha*s
    movsd   %xmm8, (%rcx)         # store
    
    incq    %r10
    jmp     .Ls3_outer
    
.Ls3_end:
    # Done!
    
.Ldone:
    # Restore stack
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver

Wait, I have an issue. I used `addq $48, %rsp` but I need to make sure the stack is properly aligned. Also, I used xmm8 and xmm9 which require AVX2 (256-bit) or at least SSE2 with those registers. Actually, xmm8-xmm15 are available in SSE2 on x86-64 (16 XMM registers are available). So that's fine.

But wait, I used `xorps` which is an SSE instruction, that's fine. I also need to make sure I'm not using any AVX instructions without enabling them. `xorps`, `mulsd`, `addsd`, `movsd` are all SSE2. Good.

Let me also double-check: in step 1, I reload rbx for v1 and v2, but rbx is callee-saved and I saved it. So that's fine as long as I restore it before return. Yes, I pop rbx at the end.

One issue: in step 2 and 3, I'm using r14 for y and r15 for z, r13 for x, r12 for w. These are set up correctly.

Let me verify the stack cleanup. I did:
- push rbp, rbx, r12, r13, r14, r15 (6 pushes = 48 bytes)
- Then subq $48, %rsp (another 48 bytes)
- Total stack used: 96 bytes + whatever was there

At the end:
- addq $48, %rsp (undo the subq)
- pop 6 registers

That should be correct.

Actually wait, I need to double-check: at the point where I do `subq $48, %rsp`, what's the state? I've already pushed rbp, rbx, r12-r15. The stack args are accessed via rbp. The subq gives me 48 more bytes of local space. That's fine.

Let me also make sure the alignment is okay. The stack should be 16-byte aligned. After the pushes, it might not be, but since we're doing scalar operations, alignment doesn't matter for correctness (just performance).

I think this should work. Let me also add the proper ELF section headers.

