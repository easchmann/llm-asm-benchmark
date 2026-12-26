    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV calling convention:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   Stack args (after return address):
#     8(%rsp) = w
#     16(%rsp) = x
#     24(%rsp) = y
#     32(%rsp) = z

gemver:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # align to 16

    # Save alpha and beta on stack
    movsd %xmm0, 0(%rsp)     # save alpha
    movsd %xmm1, 8(%rsp)     # save beta

    # Initial register allocation:
    # r12 = n
    r12 = %rdi
    movq %rdi, %r12

    # r13 = A
    movq %rsi, %r13

    # r14 = u1
    movq %rdx, %r14

    # rbx = v1
    movq %rcx, %rbx

    # r15 = u2
    movq %r8, %r15

    # Need v2 - save it
    movq %r9, %rbp            # rbp = v2

    # Load stack args (after our pushes and subq, offsets change)
    # At entry: rsp points to ret addr
    # Stack args at: 8(rsp), 16(rsp), 24(rsp), 32(rsp)
    # After 6 pushes: rsp = orig - 48
    # After subq $8: rsp = orig - 56
    # So stack args are now at:
    #   (orig+8) = (rsp+56)+8 = 64(%rsp)
    #   (orig+16) = 72(%rsp)
    #   (orig+24) = 80(%rsp)
    #   (orig+32) = 88(%rsp)
    # But we used 0(%rsp) and 8(%rsp) for alpha/beta, so:
    #   w = 64(%rsp)
    #   x = 72(%rsp)
    #   y = 80(%rsp)
    #   z = 88(%rsp)

    movq 64(%rsp), %r10      # r10 = w
    movq 72(%rsp), %r11      # r11 = x
    movq 80(%rsp), %r9       # r9 = y
    movq 88(%rsp), %r8       # r8 = z

    # Save w, x, y, z for later - push them
    pushq %r10               # save w
    pushq %r11               # save x
    pushq %r9                # save y
    pushq %r8                # save z

    # Now stack layout (top to bottom):
    #   [rsp]   = z
    #   [rsp+8] = y
    #   [rsp+16] = x
    #   [rsp+24] = w
    #   [rsp+32] = alpha
    #   [rsp+40] = beta
    #   [rsp+48] = saved regs (6 regs = 48 bytes)
    #   [rsp+?]  = return addr

    # Allocate temporary buffer for t (n*8 bytes), aligned to 32
    movq %r12, %rax
    shlq $3, %rax            # n*8 bytes
    addq $31, %rax
    andq $-32, %rax          # round up to multiple of 32
    subq %rax, %rsp          # allocate
    movq %rsp, %r15          # r15 = t buffer

    # Now we have:
    # r12 = n
    # r13 = A
    # r14 = u1
    # rbx = v1
    # rbp = v2
    # r15 = t buffer (and u2 is gone, but we saved it? No - we overwrote r15)
    # We still need u2. Let's save u2 somewhere else.

    # Actually u2 was in r8, we saved it on stack (as z), then reused r8 for z.
    # We need u2. Let's save it in a different way.
    # Since we already pushed z, y, x, w, alpha/beta, and allocated t:
    # We can save u2 in a callee-saved reg. Mov r8 (original u2) to r9? But r9 is y.
    # Let's just reload from original stack if needed, or save in a spare.

    # Simpler: save u2 in r14 stack region? Actually we can use rbp for v2, rbx for v1,
    # r14 for u1, and use r15 for u2 (but we used r15 for t buffer).
    # Let's move t buffer to something else. rsp is t buffer. Use r15 for u2.

    # Allocate t buffer to rsp, and save u2 in r15 (overwriting - but we saved u2 already? No)
    # Let's restart with cleaner register allocation.

    # Cleanup and restart: push everything back
    addq %rax, %rsp          # undo t allocation
    popq %r8                 # z
    popq %r9                 # y
    popq %r11                # x
    popq %r10                # w

    # Now we have stack:
    # [rsp] = alpha
    # [rsp+8] = beta
    # [rsp+16..] = saved regs and ret
    # And we have:
    # r12=n, r13=A, r14=u1, rbx=v1, rbp=v2, r10=w, r11=x, r9=y, r8=z

    # Save u2 - it was in r15 originally? No, u2 was in r8, which we clobbered.
    # Let's just store u2 somewhere safe before we clobber r8.
    # We still have original u2 value? No, r8 was overwritten.
    # This is getting messy. Let's start over with a clean register assignment.

    # ----- CLEAN IMPLEMENTATION -----

    # At entry:
    # rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # Stack: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z

    # Save all callee-saved and allocate local stack space
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # align

    # Save alpha/beta
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)

    # Register assignment:
    # r12 = n
    movq %rdi, %r12

    # r13 = A
    movq %rsi, %r13

    # r14 = u1
    movq %rdx, %r14

    # rbx = v1
    movq %rcx, %rbx

    # r15 = u2
    movq %r8, %r15

    # rbp = v2
    movq %r9, %rbp

    # Load stack args (after pushes + subq):
    # Original stack args at 8,16,24,32 from original rsp
    # After 6 pushes + subq $8, current rsp = orig - 56
    # So: w = 64(%rsp), x = 72(%rsp), y = 80(%rsp), z = 88(%rsp)
    movq 64(%rsp), %rsi      # w
    movq 72(%rsp), %rdi      # x
    movq 80(%rsp), %rdx      # y
    movq 88(%rsp), %rcx      # z

    # Push these for later use
    pushq %rsi               # w
    pushq %rdi               # x
    pushq %rdx               # y
    pushq %rcx               # z

    # Now stack (top to bottom):
    # [rsp]   = z
    # [rsp+8] = y
    # [rsp+16] = x
    # [rsp+24] = w
    # [rsp+32] = alpha
    # [rsp+40] = beta
    # [rsp+48..96] = saved regs (6)
    # [rsp+96] = return addr

    # Allocate t buffer (n*8 bytes, aligned to 32)
    movq %r12, %rax
    shlq $3, %rax            # n*8
    addq $31, %rax
    andq $-32, %rax
    subq %rax, %rsp
    movq %rsp, %r11          # r11 = t buffer

    # Now we have:
    # r12 = n
    # r13 = A
    # r14 = u1
    # rbx = v1
    # r15 = u2
    # rbp = v2
    # r11 = t buffer
    # Stack: z, y, x, w, alpha, beta, saved regs, ret

    # ===== STEP 1: A = A + u1*v1^T + u2*v2^T =====
    xorl %eax, %eax          # i = 0
.L1_outer:
    cmpq %r12, %rax
    jge .L1_done

    # Load u1[i], u2[i]
    movsd (%r14,%rax,8), %xmm0    # u1[i]
    movsd (%r15,%rax,8), %xmm1    # u2[i]
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    # Compute A row address: rcx = A + i*n*8
    movq %r12, %rcx
    shlq $3, %rcx            # n*8
    imulq %rax, %rcx
    addq %r13, %rcx          # rcx = &A[i][0]

    # Inner loop over columns
    xorl %edx, %edx          # j = 0
.L1_inner:
    cmpq %r12, %rdx
    jge .L1_next_row

    # Process 4 elements at a time if possible
    leaq 4(%rdx), %r8
    cmpq %r12, %r8
    jg .L1_scalar

    # Load v1[j..j+3], v2[j..j+3]
    vmovupd (%rbx,%rdx,8), %ymm2    # v1[j..j+3]
    vmovupd (%rbp,%rdx,8), %ymm3    # v2[j..j+3]

    # Load A[i,j..j+3]
    vmovupd (%rcx,%rdx,8), %ymm4

    # A += u1[i]*v1 + u2[i]*v2
    vmulpd %ymm0, %ymm2, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmulpd %ymm1, %ymm3, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4

    # Store
    vmovupd %ymm4, (%rcx,%rdx,8)

    addq $4, %rdx
    jmp .L1_inner

.L1_scalar:
    # Handle remaining 1-3 elements
    cmpq %r12, %rdx
    jge .L1_next_row

    movsd (%rbx,%rdx,8), %xmm2    # v1[j]
    movsd (%rbp,%rdx,8), %xmm3    # v2[j]
    movsd (%rcx,%rdx,8), %xmm4    # A[i,j]

    mulsd %xmm0, %xmm2            # u1[i]*v1[j]
    mulsd %xmm1, %xmm3            # u2[i]*v2[j]
    addsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rcx,%rdx,8)

    incq %rdx
    jmp .L1_scalar

.L1_next_row:
    incq %rax
    jmp .L1_outer

.L1_done:

    # ===== STEP 2: x = x + beta * A^T * y + z =====
    # First compute t = A^T * y

    # Zero out t buffer
    movq %r12, %rcx
    xorps %xmm0, %xmm0
    xorl %edx, %edx
.L_zero_t:
    cmpq %rcx, %rdx
    jge .L_zero_done
    movsd %xmm0, (%r11,%rdx,8)
    incq %rdx
    jmp .L_zero_t
.L_zero_done:

    # Get y pointer from stack
    movq 8(%rsp), %r8        # y

    # For each row i: t += y[i] * A[i,:]
    xorl %eax, %eax          # i = 0
.L2_outer:
    cmpq %r12, %rax
    jge .L2_done

    movsd (%r8,%rax,8), %xmm0    # y[i]
    vbroadcastsd %xmm0, %ymm0

    # A row address
    movq %r12, %rcx
    shlq $3, %rcx            # n*8
    imulq %rax, %rcx
    addq %r13, %rcx          # rcx = &A[i][0]

    # Inner loop over columns
    xorl %edx, %edx          # j = 0
.L2_inner:
    cmpq %r12, %rdx
    jge .L2_next_row

    # Process 4 at a time
    leaq 4(%rdx), %rsi
    cmpq %r12, %rsi
    jg .L2_scalar

    # t[j..j+3] += y[i] * A[i,j..j+3]
    vmovupd (%rcx,%rdx,8), %ymm1      # A[i,j..j+3]
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r11,%rdx,8), %ymm2      # t[j..j+3]
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rdx,8)

    addq $4, %rdx
    jmp .L2_inner

.L2_scalar:
    cmpq %r12, %rdx
    jge .L2_next_row

    movsd (%rcx,%rdx,8), %xmm1    # A[i,j]
    mulsd %xmm0, %xmm1            # y[i]*A[i,j]
    movsd (%r11,%rdx,8), %xmm2    # t[j]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r11,%rdx,8)

    incq %rdx
    jmp .L2_scalar

.L2_next_row:
    incq %rax
    jmp .L2_outer

.L2_done:

    # Now: x = x + beta*t + z
    # Get pointers from stack
    movq 16(%rsp), %r8       # x
    movq (%rsp), %r9         # z
    movsd 40(%rsp), %xmm5    # beta (we stored at 8(%rsp) initially, but after pushes it's at 40(%rsp)? Let's recalc:
    # We stored beta at 8(%rsp) before pushing w,x,y,z.
    # After pushing 4 things (z,y,x,w), stack moves down by 32 bytes.
    # So beta is now at 8(%rsp) + 32 = 40(%rsp). Yes.
    # alpha is at 0(%rsp)+32 = 32(%rsp).

    # Actually we need to be careful - after allocating t buffer, rsp changed.
    # Let's just recompute from original layout:
    # We had: [rsp] = z, [rsp+8] = y, [rsp+16] = x, [rsp+24] = w,
    #         [rsp+32] = alpha, [rsp+40] = beta.
    # Then we did subq to allocate t. After that, rsp points to t buffer.
    # So offsets to z,y,x,w,alpha,beta are still the same from the last "rsp" before t alloc.
    # The "rsp" we reference after allocation is different.
    # Let's store the pointers before we overwrite rsp.

    # At this point, rsp points to the t buffer. The stack layout relative to that:
    # [rsp] = t buffer (n*8 bytes)
    # [rsp + t_size] = z, then y, x, w, alpha, beta, saved regs...

    # We don't know t_size at runtime. But we can just reference via offsets from the saved rsp.
    # Let's use an alternative: store z,y,x,w in registers before pushing.
    # Actually easiest: save them in callee-saved regs directly.

    # Let me change: after loading w,x,y,z from stack, store them in callee-saved regs:
    # r10=w, r11=x, r8=y, r9=z (we already have r11=x, r8=z, but we'll store properly)

    # Too late for that. Let me just use stack offsets relative to current rsp.
    # The t buffer size = aligned(n*8). We can compute it again.

    movq %r12, %rax
    shlq $3, %rax
    addq $31, %rax
    andq $-32, %rax
    # Now rsp + rax points to z (since z was pushed last)
    addq %rax, %rsp          # temporarily strip t buffer
    # Now rsp points to z
    movq (%rsp), %r9         # z
    movq 8(%rsp), %r8        # y
    movq 16(%rsp), %r10      # x
    movq 24(%rsp), %r11      # w
    movsd 40(%rsp), %xmm5    # beta
    movsd 32(%rsp), %xmm4    # alpha
    subq %rax, %rsp          # restore t buffer

    # Now compute x = x + beta*t + z
    xorl %edx, %edx          # j = 0
.L3_xupdate:
    cmpq %r12, %rdx
    jge .L3_done

    # Process 4 at a time
    leaq 4(%rdx), %rsi
    cmpq %r12, %rsi
    jg .L3_scalar

    vmovupd (%r11,%rdx,8), %ymm0    # t[j..j+3]
    vmulpd %ymm5, %ymm0, %ymm0      # beta*t
    vmovupd (%r10,%rdx,8), %ymm1    # x[j..j+3]
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd (%r9,%rdx,8), %ymm0     # z[j..j+3]
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rdx,8)    # store x

    addq $4, %rdx
    jmp .L3_xupdate

.L3_scalar:
    cmpq %r12, %rdx
    jge .L3_done

    movsd (%r11,%rdx,8), %xmm0    # t[j]
    mulsd %xmm5, %xmm0            # beta*t
    movsd (%r10,%rdx,8), %xmm1    # x[j]
    addsd %xmm0, %xmm1
    movsd (%r9,%rdx,8), %xmm0     # z[j]
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%rdx,8)    # store x

    incq %rdx
    jmp .L3_scalar

.L3_done:

    # ===== STEP 3: w = w + alpha * A * x =====
    # For each row i: w[i] += alpha * sum_j(A[i,j] * x[j])

    # Get pointers from stack again
    movq 24(%rsp), %r11      # w (still valid)
    xorl %eax, %eax          # i = 0
.L4_outer:
    cmpq %r12, %rax
    jge .L4_done

    # Compute A row address
    movq %r12, %rcx
    shlq $3, %rcx            # n*8
    imulq %rax, %rcx
    addq %r13, %rcx          # rcx = &A[i][0]

    # Initialize sum vector to zero
    vxorps %ymm0, %ymm0, %ymm0    # sum = 0

    # Inner loop over columns
    xorl %edx, %edx          # j = 0
.L4_inner:
    cmpq %r12, %rdx
    jge .L4_dot_done

    # Process 4 at a time
    leaq 4(%rdx), %rsi
    cmpq %r12, %rsi
    jg .L4_scalar

    vmovupd (%rcx,%rdx,8), %ymm1    # A[i,j..j+3]
    vmovupd (%r10,%rdx,8), %ymm2    # x[j..j+3]
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0      # sum += A*x

    addq $4, %rdx
    jmp .L4_inner

.L4_scalar:
    cmpq %r12, %rdx
    jge .L4_dot_done

    movsd (%rcx,%rdx,8), %xmm1    # A[i,j]
    movsd (%r10,%rdx,8), %xmm2    # x[j]
    mulsd %xmm1, %xmm2
    vmovsd %xmm2, %xmm1, %xmm0    # add to sum (low lane)

    incq %rdx
    jmp .L4_scalar

.L4_dot_done:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Now xmm0[0] = sum

    # Multiply by alpha and add to w[i]
    movsd 32(%rsp), %xmm4    # alpha (still on stack)
    mulsd %xmm4, %xmm0       # alpha*sum
    movsd (%r11,%rax,8), %xmm1    # w[i]
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11,%rax,8)

    incq %rax
    jmp .L4_outer

.L4_done:

    # ===== Epilogue =====
    # Restore stack: undo t buffer allocation
    movq %r12, %rax
    shlq $3, %rax
    addq $31, %rax
    andq $-32, %rax
    addq %rax, %rsp          # deallocate t buffer

    # Pop saved registers (w,x,y,z)
    popq %rcx                # z
    popq %rdx                # y
    popq %rsi                # x
    popq %rdi                # w

    # Restore original stack
    addq $8, %rsp            # undo subq $8

    # Pop callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp

    ret
    .size gemver, .-gemver
