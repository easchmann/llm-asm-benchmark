	.text
	.globl gemver
	.type gemver, @function
	.p2align 4

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# x86-64 System V calling convention:
# Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9, then stack
# Float args: xmm0-xmm7
#
# Args:
# 1. long n          → rdi
# 2. double alpha    → xmm0
# 3. double beta     → xmm1
# 4. double *A       → rsi
# 5. const double *u1→ rdx
# 6. const double *v1→ rcx
# 7. const double *u2→ r8
# 8. const double *v2→ r9
# 9. double *w       → [rsp+8]
# 10. double *x      → [rsp+16]
# 11. const double *y→ [rsp+24]
# 12. const double *z→ [rsp+32]

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r12    # extra save for alignment, will manage carefully

    # Stack frame after pushes:
    # [rbp-8]  = saved rbp
    # [rbp-16] = saved rbx
    # [rbp-24] = saved r12
    # [rbp-32] = saved r13
    # [rbp-40] = saved r14
    # [rbp-48] = saved r15
    # [rbp-56] = saved r10
    # [rbp-64] = saved r11
    # [rbp-72] = saved r12 (duplicate, ignore)
    # [rbp-80] = w  (1st stack arg, was at [rsp+8] on entry)
    # [rbp-88] = x  (2nd stack arg)
    # [rbp-96] = y  (3rd stack arg)
    # [rbp-104]= z  (4th stack arg)
    
    # Wait, the stack arguments are at fixed offsets from the original rsp.
    # On entry: rsp pointed to the first stack arg.
    # After pushq %rbp, rsp -= 8
    # After 7 more pushes, rsp -= 56
    # So total: rsp has decreased by 64 from entry.
    # The stack args that were at [entry_rsp+8], [entry_rsp+16], etc.
    # are now at [rbp-8+8], [rbp-8+16], etc. = [rbp], [rbp+8]... no.
    
    # Let me re-derive. On function entry:
    # rsp = entry_rsp
    # [entry_rsp+8]  = w
    # [entry_rsp+16] = x
    # [entry_rsp+24] = y
    # [entry_rsp+32] = z
    #
    # After: pushq %rbp  => rsp = entry_rsp - 8
    #        movq %rsp, %rbp  => rbp = entry_rsp - 8
    #        pushq %rbx  => rsp = entry_rsp - 16
    #        pushq %r12  => rsp = entry_rsp - 24
    #        pushq %r13  => rsp = entry_rsp - 32
    #        pushq %r14  => rsp = entry_rsp - 40
    #        pushq %r15  => rsp = entry_rsp - 48
    #        pushq %r10  => rsp = entry_rsp - 56
    #        pushq %r11  => rsp = entry_rsp - 64
    #        pushq %r12  => rsp = entry_rsp - 72
    #
    # So: entry_rsp = rbp + 8
    # [entry_rsp+8]  = [rbp+8+8]  = [rbp+16] = w
    # [entry_rsp+16] = [rbp+8+16] = [rbp+24] = x
    # [entry_rsp+24] = [rbp+8+24] = [rbp+32] = y
    # [entry_rsp+32] = [rbp+8+32] = [rbp+40] = z
    
    movq    16(%rbp), %r10   # r10 = w
    movq    24(%rbp), %r11   # r11 = x
    movq    32(%rbp), %r13   # r13 = y
    movq    40(%rbp), %r12   # r12 = z (wait, I pushed r12 twice, let me use r15 for z)
    # Actually r12 was saved, let me just use rdi for z since it's free after loading n
    movq    40(%rbp), %rdi   # rdi = z (rdi was n, we already saved n to rbx)

    # Now set up working registers
    movq    %rdi, %rax       # Wait, rdi is now z. n is still in... we lost rdi.
    # Actually, let me save n first before overwriting rdi.
    
    # Let me redo this more carefully.

    # On entry, rdi = n. Let me save it immediately.
    # But I already overwrote it. Let me start over.

	# Actually, let me rewrite the whole prologue properly.

	# I'll pop everything and restart with a cleaner approach.
	popq    %r12
	popq    %r11
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

# Let me start completely fresh with a cleaner approach.
	.p2align 4
gemver:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # On entry:
    # rdi = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # [rsp+8]  = w (but rsp has changed due to pushes)
    # [rsp+16] = x
    # [rsp+24] = y
    # [rsp+32] = z
    #
    # After 6 pushes, rsp has decreased by 48.
    # The original stack args are now at [rsp+48+8], [rsp+48+16], etc.
    # i.e., [rsp+56], [rsp+64], [rsp+72], [rsp+80]
    #
    # Wait, that's not right either. Let me think again.
    # On entry: rsp = R
    # [R+8]  = w
    # [R+16] = x
    # [R+24] = y
    # [R+32] = z
    #
    # After 6 pushes (rbp, rbx, r12, r13, r14, r15):
    # rsp = R - 48
    #
    # So [R+8]  = [rsp+48+8]  = [rsp+56]
    #    [R+16] = [rsp+48+16] = [rsp+64]
    #    [R+24] = [rsp+48+24] = [rsp+72]
    #    [R+32] = [rsp+48+32] = [rsp+80]

    movq    %rdi, %rbx       # rbx = n
    movq    %rsi, %r14       # r14 = A
    movq    %rdx, %r15       # r15 = u1
    movq    %rcx, %r12       # r12 = v1
    movq    %r8,  %r13       # r13 = u2
    # r9 = v2, keep in r9
    # rdi = n (saved in rbx), can reuse rdi

    movq    56(%rsp), %r10   # r10 = w  -- wait, r10 is not callee-saved, but we can use it
    movq    64(%rsp), %r11   # r11 = x
    movq    72(%rsp), %rdi   # rdi = y
    movq    80(%rsp), %rsi   # rsi = z (reuse rsi, A is in r14)

    # Floating point: alpha in xmm0, beta in xmm1
    movsd   %xmm0, %xmm2     # xmm2 = alpha
    movsd   %xmm1, %xmm3     # xmm3 = beta

    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq    $0, %rax         # rax = i
.Lgemver_i1:
    cmpq    %rbx, %rax
    jge     .Lgemver_i1_end

    # Row base: A + i*n
    imulq   %rbx, %rax       # rax = i*n (temporarily, we need to save i)
    # Actually, let me use a different approach.
    # Let r12 be v1 (already), r13 = u2, r9 = v2, r15 = u1
    # I need a loop counter for j. Let me use r14 as A base, and use rax for i, rsi for j? No, rsi is z.
    # Let me use rdx for j loop.

    # Restore i: I overwrote rax with i*n. Let me do this differently.
    # Let me use: rax = i, and compute address in another register.

    # Start over with cleaner register allocation:
    # rbx = n
    # r14 = A
    # r15 = u1
    # r12 = v1
    # r13 = u2
    # r9  = v2
    # r10 = w
    # r11 = x
    # rdi = y
    # rsi = z
    # rdx = used as j counter
    # rax = used as i counter
    # rcx = temporary

    # Let me restart the loop properly.
    # I need to undo the imul. Let me just reload i.
    # This is getting messy. Let me write it cleanly.

    # Actually, I already clobbered rax. Let me just redo the loop structure.
    # I'll use a different register for i. Let me use r10 for i? No, r10 is w.
    # Let me use rcx for i, and rdx for j.

    # Ugh, I'm overthinking this. Let me just write clean code.

    # Pop everything and restart.
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

	# Clean version:
	.p2align 4
	.globl gemver
	.type gemver, @function
gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Args on entry:
    # rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z
    # After 6 pushes, original stack args at [rsp+48+8], [rsp+48+16], [rsp+48+24], [rsp+48+32]

    movq    %rdi, %rbx       # rbx = n
    movq    %rsi, %r14       # r14 = A
    movq    %rdx, %r15       # r15 = u1
    movq    %rcx, %r12       # r12 = v1
    movq    %r8,  %r13       # r13 = u2
    # r9 = v2 (keep)
    movq    56(%rsp), %r10   # r10 = w
    movq    64(%rsp), %r11   # r11 = x
    movq    72(%rsp), %rdi   # rdi = y
    movq    80(%rsp), %rsi   # rsi = z

    movsd   %xmm0, %xmm2     # xmm2 = alpha
    movsd   %xmm1, %xmm3     # xmm3 = beta

    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %ecx, %ecx       # rcx = i = 0
.Lstep1_i:
    cmpq    %rbx, %rcx
    jge     .Lstep1_done

    # Compute row offset: i * n
    movq    %rcx, %rax
    imulq   %rbx, %rax       # rax = i * n (in elements)
    leaq    (%r14, %rax, 8), %rdx  # rdx = &A[i][0]

    # Load u1[i] and u2[i]
    leaq    (%r15, %rcx, 8), %rax
    movsd   (%rax), %xmm4     # xmm4 = u1[i]
    leaq    (%r13, %rcx, 8), %rax
    movsd   (%rax), %xmm5     # xmm5 = u2[i]

    # Inner loop: j = 0 to n-1
    xorl    %esi, %esi       # rsi = j, but rsi is z! Use another register.
    # Use r8 for j? r8 is u2, saved in r13. So r8 is free.
    xorl    %r8d, %r8d       # r8 = j = 0
.Lstep1_j:
    cmpq    %rbx, %r8
    jge     .Lstep1_i_next

    # Load v1[j] and v2[j]
    leaq    (%r12, %r8, 8), %rax
    movsd   (%rax), %xmm6     # xmm6 = v1[j]
    leaq    (%r9, %r8, 8), %rax
    movsd   (%rax), %xmm7     # xmm7 = v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm4, %xmm6      # xmm6 = u1[i]*v1[j]
    mulsd   %xmm5, %xmm7      # xmm7 = u2[i]*v2[j]
    addsd   %xmm6, %xmm7      # xmm7 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i][j] += xmm7
    leaq    (%rdx, %r8, 8), %rax
    movsd   (%rax), %xmm0
    addsd   %xmm7, %xmm0
    movsd   %xmm0, (%rax)

    incq    %r8
    jmp     .Lstep1_j
.Lstep1_i_next:
    incq    %rcx
    jmp     .Lstep1_i
.Lstep1_done:

    # Step 2: x[i] = beta * (A^T * y)[i] + z[i]
    # (A^T * y)[i] = sum_j A[j][i] * y[j]
    xorl    %ecx, %ecx       # rcx = i = 0
.Lstep2_i:
    cmpq    %rbx, %rcx
    jge     .Lstep2_done

    # Accumulator for dot product
    xorpd   %xmm0, %xmm0     # xmm0 = 0

    xorl    %r8d, %r8d       # r8 = j = 0
.Lstep2_j:
    cmpq    %rbx, %r8
    jge     .Lstep2_j_done

    # A[j][i] is at A + j*n + i
    movq    %r8, %rax
    imulq   %rbx, %rax       # rax = j*n
    addq    %rcx, %rax       # rax = j*n + i
    leaq    (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm1     # xmm1 = A[j][i]

    # y[j]
    leaq    (%rdi, %r8, 8), %rax
    movsd   (%rax), %xmm6     # xmm6 = y[j]

    mulsd   %xmm1, %xmm6      # xmm6 = A[j][i] * y[j]
    addsd   %xmm6, %xmm0     # xmm0 += A[j][i] * y[j]

    incq    %r8
    jmp     .Lstep2_j
.Lstep2_j_done:

    # x[i] = beta * xmm0 + z[i]
    mulsd   %xmm3, %xmm0     # xmm0 = beta * (A^T * y)[i]

    leaq    (%rsi, %rcx, 8), %rax
    movsd   (%rax), %xmm1     # xmm1 = z[i]
    addsd   %xmm1, %xmm0     # xmm0 = beta * (A^T * y)[i] + z[i]

    leaq    (%r11, %rcx, 8), %rax
    movsd   %xmm0, (%rax)

    incq    %rcx
    jmp     .Lstep2_i
.Lstep2_done:

    # Step 3: w[i] += alpha * (A * x)[i]
    # (A * x)[i] = sum_j A[i][j] * x[j]
    xorl    %ecx, %ecx       # rcx = i = 0
.Lstep3_i:
    cmpq    %rbx, %rcx
    jge     .Lstep3_done

    xorpd   %xmm0, %xmm0     # accumulator = 0

    xorl    %r8d, %r8d       # r8 = j = 0
.Lstep3_j:
    cmpq    %rbx, %r8
    jge     .Lstep3_j_done

    # A[i][j] = A + i*n + j
    movq    %rcx, %rax
    imulq   %rbx, %rax       # rax = i*n
    addq    %r8, %rax        # rax = i*n + j
    leaq    (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm1     # xmm1 = A[i][j]

    # x[j]
    leaq    (%r11, %r8, 8), %rax
    movsd   (%rax), %xmm6     # xmm6 = x[j]

    mulsd   %xmm1, %xmm6      # xmm6 = A[i][j] * x[j]
    addsd   %xmm6, %xmm0     # xmm0 += A[i][j] * x[j]

    incq    %r8
    jmp     .Lstep3_j
.Lstep3_j_done:

    # w[i] += alpha * xmm0
    mulsd   %xmm2, %xmm0     # xmm0 = alpha * (A * x)[i]

    leaq    (%r10, %rcx, 8), %rax
    movsd   (%rax), %xmm1     # xmm1 = w[i]
    addsd   %xmm0, %xmm1     # xmm1 = w[i] + alpha * (A * x)[i]
    movsd   %xmm1, (%rax)

    incq    %rcx
    jmp     .Lstep3_i
.Lstep3_done:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
