    .globl gemver
    .type gemver, @function
gemver:
    # System V x86-64 calling convention:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # [rsp+8] = w
    # [rsp+16] = x
    # [rsp+24] = y
    # [rsp+32] = z

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $0, %rsp  # alignment

    # Load arguments
    mov %rdi, %rbx       # n
    mov %rsi, %r12       # A
    mov %rdx, %r13       # u1
    mov %rcx, %r14       # v1
    mov %r8, %r15        # u2
    mov %r9, %r11        # v2
    mov (%rsp+16), %r10  # w  (after pushes: rsp points to saved r15, so [rsp+16] is w)
    # Wait, let me recalculate. We pushed rbp, rbx, r12, r13, r14, r15. That's 6 pushes = 48 bytes.
    # Original rsp was at entry. After pushes, rsp = entry_rsp - 48.
    # The arguments after the first 6 registers are at entry_rsp+8 (w), entry_rsp+16 (x), entry_rsp+24 (y), entry_rsp+32 (z).
    # So from current rsp: w is at rsp+48+8 = rsp+56, x at rsp+64, y at rsp+72, z at rsp+80.
    mov 56(%rsp), %r10   # w
    mov 64(%rsp), %rcx   # x  (reuse rcx, we don't need v1 anymore... actually we do, let me be more careful)

    # Let me redo this more carefully.
    # At function entry:
    #   %rdi = n
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #   %rsi = A
    #   %rdx = u1
    #   %rcx = v1
    #   %r8 = u2
    #   %r9 = v2
    #   stack: [rsp+0] = return addr, [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z

    # We pushed: rbp, rbx, r12, r13, r14, r15 (6 registers, 48 bytes)
    # So current rsp = old_rsp - 48
    # w is at old_rsp + 8 = current_rsp + 48 + 8 = current_rsp + 56
    # x is at old_rsp + 16 = current_rsp + 64
    # y is at old_rsp + 24 = current_rsp + 72
    # z is at old_rsp + 32 = current_rsp + 80

    mov 56(%rsp), %r10   # w
    mov 64(%rsp), %r11   # x  -- wait, I used r11 for v2. Let me use different registers.

    # Let me restart with a cleaner register allocation:
    # Save callee-saved registers we'll use
    # We need: n, A, u1, v1, u2, v2, w, x, y, z, alpha, beta

    # Let me just re-read from the stack properly.

    # Actually, let me redo the entire function with proper setup.

    # Restore what we pushed to keep things clean
    add $32, %rsp  # pop 4 of the 6 pushed registers back (we'll re-push or just use stack)

    # This is getting messy. Let me start fresh.

    .text
    .globl gemver
    .type gemver, @function

gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11

    # Now stack layout (from rbp):
    # rbp+0: saved rbp
    # rbp-8: saved rbx
    # rbp-16: saved r12
    # rbp-24: saved r13
    # rbp-32: saved r14
    # rbp-40: saved r15
    # rbp-48: saved r11
    # rbp-56: return address (original rsp at entry)
    # rbp-48+8 = rbp-40: no wait.

    # Let me think again. At entry, rsp points to return address.
    # After "push rbp; mov rsp,rbp", rbp = rsp_at_entry (which points to return addr)
    # Then each push decrements rsp.
    # After 6 pushes (rbx, r12, r13, r14, r15, r11), rsp = rbp - 48.
    # The return address is at rbp (since rbp was set to rsp after first push, which was the return addr location).
    # Wait no. Let me be precise.

    # Entry: rsp = S
    # [S] = return address
    # [S+8] = w
    # [S+16] = x
    # [S+24] = y
    # [S+32] = z

    # push rbp: rsp = S-8, [S-8] = old rbp
    # mov rsp, rbp: rbp = S-8
    # push rbx: rsp = S-16
    # push r12: rsp = S-24
    # push r13: rsp = S-32
    # push r14: rsp = S-40
    # push r15: rsp = S-48
    # push r11: rsp = S-56

    # So:
    # [rbp] = [S-8] = old rbp
    # [rbp-8] = [S-16] = saved rbx
    # [rbp-16] = [S-24] = saved r12
    # [rbp-24] = [S-32] = saved r13
    # [rbp-32] = [S-40] = saved r14
    # [rbp-40] = [S-48] = saved r15
    # [rbp-48] = [S-56] = saved r11
    # [rbp+8] = [S] = return address
    # [rbp+16] = [S+8] = w
    # [rbp+24] = [S+16] = x
    # [rbp+32] = [S+24] = y
    # [rbp+40] = [S+32] = z

    # Great! So:
    # n = %rdi
    # alpha = %xmm0
    # beta = %xmm1
    # A = %rsi
    # u1 = %rdx
    # v1 = %rcx
    # u2 = %r8
    # v2 = %r9
    # w = [rbp+16]
    # x = [rbp+24]
    # y = [rbp+32]
    # z = [rbp+40]

    # Save alpha and beta in xmm registers we won't clobber
    movaps %xmm0, 0(%rsp)   # save alpha
    movaps %xmm1, 16(%rsp)  # save beta

    # Load pointers
    mov %rdi, %rbx          # n
    mov %rsi, %r12          # A
    mov %rdx, %r13          # u1
    mov %rcx, %r14          # v1
    mov %r8, %r15           # u2
    mov %r9, %r10           # v2
    mov 16(%rbp), %r11      # w
    # Wait, I used r11. Let me use rdi for w or something else.
    # Actually r10 is free. Let me use:
    # r12 = A, r13 = u1, r14 = v1, r15 = u2, r10 = v2, r11 = w
    # I need more registers. Let me just load from stack as needed.

    # Let me use a different approach: just index from rbp for the stack args.

    # Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # This is: for i in 0..n-1: for j in 0..n-1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]

    mov %rbx, %r11  # i = 0
    cmp $0, %rbx
    je 3f           # if n==0, skip all (but n>=1 per spec)

1:  # outer i loop
    test %r11, %r11
    je 3f

    # inner j loop for current i
    mov $0, %r10    # j = 0
    lea (%r12,%r11,8), %r9  # r9 = A + i*8 (start of row i)

2:  # inner j loop
    cmp %rbx, %r10
    je 4f

    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Load u1[i], v1[j], u2[i], v2[j]
    movsd 0(%r13,%r11,8), %xmm0   # u1[i]
    movsd 0(%r14,%r10,8), %xmm1   # v1[j]
    mulsd %xmm1, %xmm0              # u1[i]*v1[j]

    movsd 0(%r15,%r11,8), %xmm2    # u2[i]
    movsd 0(%r10,8)(%r12), %xmm3   # wait, v2 is r10? No, r10 is j.
    # I need v2 pointer. Let me reload.

    # This is getting messy. Let me just write it out carefully.

    # Restart with cleaner code.
    jmp 99f

    .section .text
    .globl gemver
    .type gemver, @function

gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11
    push %r10

    # Save alpha, beta
    movaps %xmm0, 0(%rsp)
    movaps %xmm1, 16(%rsp)

    # Save pointers to locals (using rbp-relative)
    mov %rdi, -24(%rbp)   # n
    mov %rsi, -32(%rbp)   # A
    mov %rdx, -40(%rbp)   # u1
    mov %rcx, -48(%rbp)   # v1
    mov %r8, -56(%rbp)    # u2
    mov %r9, -64(%rbp)    # v2
    mov 16(%rbp), -72(%rbp)  # w (from [rbp+16])
    mov 24(%rbp), -80(%rbp)  # x (from [rbp+24])
    mov 32(%rbp), -88(%rbp)  # y (from [rbp+32])
    mov 40(%rbp), -96(%rbp)  # z (from [rbp+40])

    # Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    mov $0, %r11          # i
    cmpq $0, -24(%rbp)
    je .Lend

.L1_outer:
    cmpq %r11, -24(%rbp)
    je .L2_outer

    mov $0, %r10          # j
.L1_inner:
    cmpq %r10, -24(%rbp)
    je .L1_next_i

    # Compute A[i*n + j]
    # A base is at -32(%rbp)
    # index = i*n + j
    movq -24(%rbp), %r13   # n
    imulq %r11, %r13       # r13 = i*n
    addq %r10, %r13        # r13 = i*n + j
    movq -32(%rbp), %r12   # A
    leaq (0,%r12,8,%r13,8), %r12  # r12 = A + (i*n+j)*8
    # Wait, leaq syntax: leaq (base, index, scale, displacement)
    # We want A_ptr + (i*n+j) * 8. A_ptr is in r12 after mov.
    # Actually r12 holds A_ptr. Let me use a temp.

    # Let me just compute the address directly:
    # addr = A + (i*n + j) * 8
    # We have r13 = i*n + j (element index)
    # addr = A + r13*8

    movq -32(%rbp), %r14   # A pointer
    leaq 0(%r14,%r13,8), %r14  # r14 = A + r13*8

    # Load A[i*n+j]
    movsd (%r14), %xmm0

    # u1[i]
    movq -40(%rbp), %r13   # u1 ptr
    leaq 0(%r13,%r11,8), %r13
    movsd (%r13), %xmm1

    # v1[j]
    movq -48(%rbp), %r15   # v1 ptr
    leaq 0(%r15,%r10,8), %r15
    movsd (%r15), %xmm2

    mulsd %xmm2, %xmm1      # u1[i] * v1[j]
    addsd %xmm1, %xmm0      # A += u1[i]*v1[j]

    # u2[i]
    movq -56(%rbp), %r13   # u2 ptr
    leaq 0(%r13,%r11,8), %r13
    movsd (%r13), %xmm1

    # v2[j]
    movq -64(%rbp), %r15   # v2 ptr
    leaq 0(%r15,%r10,8), %r15
    movsd (%r15), %xmm2

    mulsd %xmm2, %xmm1      # u2[i] * v2[j]
    addsd %xmm1, %xmm0      # A += u2[i]*v2[j]

    # Store back
    movsd %xmm0, (%r14)

    incq %r10
    jmp .L1_inner

.L1_next_i:
    incq %r11
    jmp .L1_outer

.L2_outer:
    # Phase 2: x[i] += beta * sum_{j=0}^{n-1} A[j*n+i] * y[j]
    mov $0, %r11          # i
.L2_inner:
    cmpq %r11, -24(%rbp)
    je .L2_end

    # Sum = 0
    movsd $0.0, %xmm0
    mov $0, %r10          # j
.L2_j_loop:
    cmpq %r10, -24(%rbp)
    je .L2_j_end

    # A[j*n + i]
    movq -24(%rbp), %r13   # n
    imulq %r10, %r13       # j*n
    addq %r11, %r13        # j*n + i
    movq -32(%rbp), %r12   # A
    leaq 0(%r12,%r13,8), %r12

    movsd (%r12), %xmm1    # A[j*n+i]

    # y[j]
    movq -88(%rbp), %r14   # y ptr
    leaq 0(%r14,%r10,8), %r14
    movsd (%r14), %xmm2

    mulsd %xmm2, %xmm1     # A[j*n+i] * y[j]
    addsd %xmm1, %xmm0     # sum += ...

    incq %r10
    jmp .L2_j_loop

.L2_j_end:
    # x[i] += beta * sum
    movq -80(%rbp), %r12   # x ptr
    leaq 0(%r12,%r11,8), %r12
    movsd (%r12), %xmm1

    movaps 16(%rsp), %xmm2  # beta
    mulsd %xmm0, %xmm2      # beta * sum
    addsd %xmm2, %xmm1      # x[i] += beta*sum
    movsd %xmm1, (%r12)

    incq %r11
    jmp .L2_inner

.L2_end:
    # Phase 3: x[i] += z[i]
    mov $0, %r11
.L3_loop:
    cmpq %r11, -24(%rbp)
    je .L3_end

    movq -80(%rbp), %r12   # x ptr
    leaq 0(%r12,%r11,8), %r12
    movq -96(%rbp), %r13   # z ptr
    leaq 0(%r13,%r11,8), %r13

    movsd (%r12), %xmm0
    movsd (%r13), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r12)

    incq %r11
    jmp .L3_loop

.L3_end:
    # Phase 4: w[i] += alpha * sum_{j=0}^{n-1} A[i*n+j] * x[j]
    mov $0, %r11          # i
.L4_outer:
    cmpq %r11, -24(%rbp)
    je .L4_end

    movsd $0.0, %xmm0
    mov $0, %r10          # j
.L4_inner:
    cmpq %r10, -24(%rbp)
    je .L4_inner_end

    # A[i*n + j]
    movq -24(%rbp), %r13   # n
    imulq %r11, %r13       # i*n
    addq %r10, %r13        # i*n + j
    movq -32(%rbp), %r12   # A
    leaq 0(%r12,%r13,8), %r12
    movsd (%r12), %xmm1

    # x[j]
    movq -80(%rbp), %r14   # x ptr
    leaq 0(%r14,%r10,8), %r14
    movsd (%r14), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r10
    jmp .L4_inner

.L4_inner_end:
    # w[i] += alpha * sum
    movq -72(%rbp), %r12   # w ptr
    leaq 0(%r12,%r11,8), %r12
    movsd (%r12), %xmm1

    movaps 0(%rsp), %xmm2   # alpha
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r12)

    incq %r11
    jmp .L4_outer

.L4_end:
.Lend:
    pop %r10
    pop %r11
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size gemver, .-gemver
