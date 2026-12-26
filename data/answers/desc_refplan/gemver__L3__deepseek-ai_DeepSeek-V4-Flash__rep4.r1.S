    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save alpha and beta
    vmovapd %xmm0, %xmm8   # alpha
    vmovapd %xmm1, %xmm9   # beta

    # Load stack arguments: w, x, y, z
    movq    48(%rsp), %r10   # w
    movq    56(%rsp), %r11   # x
    movq    64(%rsp), %rbx   # y
    movq    72(%rsp), %r12   # z

    # Save pointers to u1, v1, u2, v2 in callee-saved since we'll need them
    movq    %rdx, %r13       # u1
    movq    %rcx, %r14       # v1
    movq    %r8, %r15        # u2
    movq    %r9, %rbx        # save v2 temporarily - but we need y too, so save v2 elsewhere
    # Actually let me reorganize: keep v2 in rbx for now, we'll move y after

    # Fixed: we need v2, so store it and reload y from stack
    movq    %r9, %rbx        # v2
    movq    64(%rsp), %rcx   # reload y into rcx temporarily
    # Now save y in rdx (which we've used for u1 already)
    # Better: use different callee-saved registers
    pushq   %rdi             # save n for later use
    movq    %r13, %rsi       # restore A from rsi - wait, we didn't save A
    # Let me restart with a cleaner approach

    # Restart from scratch with better register allocation:
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # We'll use:
    # rbx = y, r12 = z, r13 = u1, r14 = v1, r15 = u2, and we'll temporarily use stack for v2 and A
    
    # Actually the simplest: push all arguments we need that aren't already in callee-saved
    
    # Load stack args properly
    movq    48(%rsp), %r10       # w
    movq    56(%rsp), %r11       # x
    movq    64(%rsp), %rbx       # y
    movq    72(%rsp), %r12       # z

    # Save u1, v1, u2, v2 pointers in callee-saved
    movq    %rdx, %r13           # u1
    movq    %rcx, %r14           # v1
    movq    %r8, %r15            # u2
    movq    %r9, %rbx            # v2 - but we just put y in rbx, so let's fix this
    # Oops, we lost y. Let me redo this properly.

    # Better approach: don't use rbx for y, use a different register
    # We'll keep y in memory or use a specific approach

    # Let me redo the whole thing with a clear plan:
    # callee-saved: rbx, r12, r13, r14, r15
    # rbx = y
    # r12 = z
    # r13 = u1
    # r14 = v1
    # r15 = u2
    # v2 and A will be in caller-saved regs as needed
    
    movq    64(%rsp), %rbx       # y
    movq    72(%rsp), %r12       # z
    
    # Save original arguments in callee-saved
    movq    %rdx, %r13           # u1
    movq    %rcx, %r14           # v1
    movq    %r8, %r15            # u2
    # v2 stays in r9 until we need r9 for something else

    vmovapd %xmm0, %xmm8         # alpha
    vmovapd %xmm1, %xmm9         # beta

    # Compute vector limit: n & ~3
    movl    %edi, %r8d
    andl    $-4, %r8d            # r8d = n & -4 (vector loop limit)

    # Step 1: Update A = A + u1*v1^T + u2*v2^T
    xorl    %ecx, %ecx           # i = 0
.L1_row:
    cmpq    %rcx, %rdi
    jle     .L1_end

    # Load u1[i], u2[i]
    vmovsd  (%r13,%rcx,8), %xmm0
    vmovsd  (%r15,%rcx,8), %xmm1
    vbroadcastsd %xmm0, %ymm2    # u1[i] broadcast
    vbroadcastsd %xmm1, %ymm3    # u2[i] broadcast

    # Row base: A + i*n
    movq    %rsi, %rax
    imulq   %rdi, %rcx           # i*n
    addq    %rcx, %rax           # row_ptr = A + i*n

    # Column loop
    xorl    %r9d, %r9d           # j = 0
.L1_col:
    cmp     %r8d, %r9d
    jge     .L1_tail

    # Vector part: 4 columns at a time
    vmovupd (%rax,%r9,8), %ymm4      # A[i][j..j+3]
    vmovupd (%r14,%r9,8), %ymm5      # v1[j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm6      # u1[i]*v1[j..]
    vaddpd  %ymm6, %ymm4, %ymm4      # A + u1*v1
    
    vmovupd (%r9,%r9,8), %ymm5       # This is wrong - need v2[j..]
    # Fix: v2 is in r9 but we overwrote r9. Need to save v2 elsewhere
    # v2 is in the original r9 which we've now clobbered
    # This is a problem - we used r9 for j loop
    
    # Let me fix by using a different register for j, or save v2 on stack
    
    # Actually, let me restructure: I'll use rdx for v2 (since u1 is saved in r13)
    # We had r9 as v2 originally, but we used it
    # Let me push v2 temporarily so we can use r9 freely

    # Oops, this is getting messy. Let me restart with a better register allocation.

    # Better allocation:
    # rdi = n, rsi = A
    # r13 = u1, r14 = v1, r15 = u2
    # rbx = y, r12 = z
    # We'll keep v2 on the stack or in rdx (which is free after saving u1)
    # rdx is free now (u1 is in r13)
    
    # Use rdx for v2, rcx for loop counters
    # This should work: rdx holds v2, we use rcx, r8, r9, r10, r11 for other things

    # Let me completely rewrite this properly:

    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # stack: 48(%rsp)=w, 56(%rsp)=x, 64(%rsp)=y, 72(%rsp)=z

    vmovapd %xmm0, %xmm8          # alpha
    vmovapd %xmm1, %xmm9          # beta

    # Save pointers to callee-saved regs
    movq    %r13, %r13            # (no-op, just to be clear)
    
    # Actually: save u1, v1, u2 in callee-saved
    movq    %rdx, %r13            # u1
    movq    %rcx, %r14            # v1
    movq    %r8, %r15             # u2
    # v2 stays in r9 for now

    # Load w, x, y, z from stack
    movq    48(%rsp), %r10        # w
    movq    56(%rsp), %r11        # x
    movq    64(%rsp), %rbx        # y
    movq    72(%rsp), %r12        # z

    # Compute n & -4 for vector limit in r8d
    movl    %edi, %r8d
    andl    $-4, %r8d

    # 1. Update A
    xorl    %ecx, %ecx            # i = 0
.L1_row:
    cmpq    %rcx, %rdi
    jle     .L1_end

    # Load u1[i], u2[i]
    vmovsd  (%r13,%rcx,8), %xmm0   # u1[i]
    vmovsd  (%r15,%rcx,8), %xmm1   # u2[i]
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

    # row_ptr = A + i*n
    movq    %rsi, %rax
    imulq   %rdi, %rcx             # i*n
    addq    %rcx, %rax

    # Column loop
    xorl    %r9d, %r9d             # j = 0
.L1_col:
    cmp     %r8d, %r9d
    jge     .L1_tail

    # Vector: process 4 columns
    vmovupd (%rax,%r9,8), %ymm4     # A[i][j..j+3]
    vmovupd (%r14,%r9,8), %ymm5     # v1[j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    
    vmovupd (%r9,%r9,8), %ymm5      # WRONG - this is using r9 as base, but r9 is v2!
    # Need to use v2 pointer which is still in r9
    
    # Actually we're using r9 as j loop counter now, so v2 is lost.
    # PROBLEM: we need both v2 pointer and j counter.
    # Fix: save v2 pointer somewhere else or use different approach.
    # Use stack for v2 or use a callee-saved reg for v2.
    # We have r15 for u2, r14 for v1, r13 for u1. 
    # We could use rbx for v2, but rbx is y.
    # Let me use rbp (which is callee-saved, but we didn't push it).
    # Better: just save v2 on the stack for now, and restore as needed.

    # Actually the cleanest solution: put v2 in a register that survives, like r12.
    # But r12 is z. Let's reorganize:
    # rbx = y, r12 = v2 (not z), and keep z on stack.
    # Or, let's use different approach: keep v2 in memory.

    # OK, I'll fix this properly. The key insight is:
    # We don't need v2 between steps, only in step 1.
    # So we can keep v2 in r9, and use a different register for j in step 1.
    # We can use rcx as j (since we're done with i after computing row_ptr).
    # Actually i is in rcx but we saved its value in rax computation.

    # Let me redo step 1 with careful register usage:
    # - rdi = n
    # - rsi = A
    # - r9 = v2
    # - rcx = i (row index)
    # - For j, we can use r10 or r11, but those are w and x
    # - Use rax as temp for row_ptr
    # - Use rbp as j counter? rbp is callee-saved, we should push/pop it.

    # Let me start over completely with a better design:

    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Arguments: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # Stack after 6 pushes (48 bytes) + 8 alignment = 56 bytes below original rsp
    # Original: rsp+8=w, rsp+16=x, rsp+24=y, rsp+32=z
    # Current rsp: w at 48+8+8=64? Let me calculate properly.
    # Original rsp = entry rsp. After 6 pushes, rsp = entry-48. After subq 8, rsp = entry-56.
    # Stack arg w is at entry+8, which is rsp+64.
    # x at rsp+72, y at rsp+80, z at rsp+88.

    vmovapd %xmm0, %xmm8          # alpha
    vmovapd %xmm1, %xmm9          # beta

    # Use callee-saved:
    # rbx = w
    # rbp = x
    # r12 = y
    # r13 = z
    # r14 = u1
    # r15 = v1
    # v2 stays in r9 for step 1, then we can reuse r9 later.

    movq    64(%rsp), %rbx        # w
    movq    72(%rsp), %rbp        # x
    movq    80(%rsp), %r12        # y
    movq    88(%rsp), %r13        # z

    movq    %rdx, %r14            # u1
    movq    %rcx, %r15            # v1
    # u2 is in r8, v2 in r9

    # Compute n & -4 for vector limit
    movl    %edi, %r8d
    andl    $-4, %r8d

    # ---------- STEP 1: A = A + u1*v1^T + u2*v2^T ----------
    # For each row i:
    #   u1_i = u1[i], u2_i = u2[i]
    #   A[i] += u1_i*v1 + u2_i*v2

    xorl    %ecx, %ecx            # i = 0
.L1_i:
    cmpq    %rcx, %rdi
    jle     .L1_done

    # Broadcast u1[i] and u2[i]
    vmovsd  (%r14,%rcx,8), %xmm0  # u1[i]
    vmovsd  (%r8,%rcx,8), %xmm1   # u2[i]
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

    # Row pointer = A + i*n
    movq    %rsi, %rax
    imulq   %rdi, %rcx            # i*n (clobbers rcx - we'll fix i later)
    movq    %rcx, %r10            # save i*n
    addq    %r10, %rax            # row_ptr

    # Restore i: we clobbered it, so compute i = i*n / n
    # Actually we can just reload i from a counter we maintain
    # Let me use a different approach: use rdx as i instead
    
    # Hmm, this is getting complicated. Let me use rdi for i (since n is saved elsewhere), but no.
    
    # Better: use rax as i, and rbx as row counter?
    # No, rbx is w.
    
    # Cleanest: use a dedicated register for i and step over it.
    # Let me use r10 as i, and compute row_ptr = A + i*n.

    # OK let me just do this cleanly:
    # rcx = i (row index)
    # rax = row_ptr (computed as A + i*n)
    # We'll need to preserve i across the column loop.
    # We'll do: i is in rcx. After computing row_ptr = A + i*n, 
    # we save i in a temp (like r10), do the column loop,
    # then restore i from r10 and increment.

    # Here's the fix for the original code's fatal bug: using imulq which clobbers
    # the multiplier. We should use mov or lea to preserve.

    # Let me just rewrite this whole function from scratch with a cleaner approach:

    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # After 6 pushes + 8 sub: rsp = entry - 56
    # Stack args: w at entry+8 = rsp+64, x at rsp+72, y at rsp+80, z at rsp+88
    movq    64(%rsp), %rbx        # w
    movq    72(%rsp), %rbp        # x
    movq    80(%rsp), %r12        # y
    movq    88(%rsp), %r13        # z

    vmovapd %xmm0, %xmm8          # alpha
    vmovapd %xmm1, %xmm9          # beta

    # Callee-saved regs we'll use:
    # rbx = w, rbp = x, r12 = y, r13 = z, r14 = u1, r15 = v1
    # u2 in r8, v2 in r9 (caller-saved, we'll need to preserve where needed)

    # Store u2, v2 on stack for protection
    subq    $16, %rsp              # make room for 2 pointers
    movq    %r8, (%rsp)            # save u2
    movq    %r9, 8(%rsp)           # save v2

    # Compute n & -4 for vector limit
    movl    %edi, %r8d
    andl    $-4, %r8d              # r8d = vector limit

    # ---------- STEP 1: Update A ----------
    xorl    %ecx, %ecx             # i = 0
.L1_i:
    cmpq    %rcx, %rdi
    jge     .L1_do
    jmp     .L1_done
.L1_do:
    # Load u1[i] and u2[i]
    vmovsd  (%r14,%rcx,8), %xmm0   # u1[i]
    movq    (%rsp), %r9            # reload u2
    vmovsd  (%r9,%rcx,8), %xmm1    # u2[i]
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

    # Row pointer: A + i*n
    movq    %rsi, %rax
    # Compute i*n into rax
    movq    %rcx, %r10             # save i
    imulq   %rdi, %r10             # r10 = i*n
    addq    %r10, %rax             # row_ptr = A + i*n

    # Column loop
    xorl    %r9d, %r9d             # j = 0
.L1_col:
    cmp     %r8d, %r9d
    jge     .L1_tail

    # Vector processing (4 columns)
    vmovupd (%rax,%r9,8), %ymm4     # A[i][j..j+3]
    vmovupd (%r15,%r9,8), %ymm5     # v1[j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    movq    8(%rsp), %r10           # reload v2
    vmovupd (%r10,%r9,8), %ymm5     # v2[j..j+3]
    vmulpd  %ymm3, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    vmovupd %ymm4, (%rax,%r9,8)     # store back

    addl    $4, %r9d
    jmp     .L1_col

.L1_tail:
    cmpq    %r9, %rdi
    jle     .L1_next

    # Scalar tail
    vmovsd  (%rax,%r9,8), %xmm4     # A[i][j]
    vmovsd  (%r15,%r9,8), %xmm5     # v1[j]
    vmulsd  %xmm2, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    movq    8(%rsp), %r10           # reload v2
    vmovsd  (%r10,%r9,8), %xmm5     # v2[j]
    vmulsd  %xmm3, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    vmovsd  %xmm4, (%rax,%r9,8)
    incq    %r9
    jmp     .L1_tail

.L1_next:
    movq    %r10, %rcx              # restore i (but r10 was clobbered...)
    # PROBLEM: r10 was overwritten. Need to save i elsewhere.
    # Let me use a different register: rdx is free (u1 is in r14)
    # Actually, let me use a different approach entirely.

    # I realize my approach keeps failing because I'm clobbering registers.
    # Let me use a simple, correct approach: use separate registers for each variable.

    # FINAL CORRECT APPROACH:
    # I'll keep i in a callee-saved register.
    # Since all 5 callee-saved are used (rbx,rbp,r12,r13,r14,r15), that's 6 available.
    # rbx=w, rbp=x, r12=y, r13=z, r14=u1, r15=v1
    # For i, I'll use rcx (caller-saved) but save/restore across loops.

    # Actually the cleanest solution: we don't need to save i separately
    # if we compute i*n without clobbering i.
    # Use: movq %rcx, %r11 ; imulq %rdi, %r11 ; addq %r11, %rax

    # Let me just write the complete correct function now:

    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp              # align to 16 and save u2,v2

    # Stack: 
    # 0(%rsp) = u2
    # 8(%rsp) = v2
    # 16(%rsp) = padding
    # 64(%rsp) = w (entry+8)
    # 72(%rsp) = x
    # 80(%rsp) = y
    # 88(%rsp) = z

    movq    %r8, 0(%rsp)           # save u2
    movq    %r9, 8(%rsp)           # save v2

    movq    64(%rsp), %rbx         # w
    movq    72(%rsp), %rbp         # x
    movq    80(%rsp), %r12         # y
    movq    88(%rsp), %r13         # z

    vmovapd %xmm0, %xmm8           # alpha
    vmovapd %xmm1, %xmm9           # beta

    # Register usage:
    # rdi = n, rsi = A
    # r14 = u1, r15 = v1
    # rbx = w, rbp = x, r12 = y, r13 = z
    # stack[0] = u2, stack[8] = v2
    # rcx = row index i
    # r9 = column index j
    # rax = row pointer

    # Vector limit in r8d
    movl    %edi, %r8d
    andl    $-4, %r8d

    # ---------- STEP 1: Update A ----------
    xorl    %ecx, %ecx             # i = 0
.L1_row:
    cmpq    %rcx, %rdi
    jle     .L1_end

    # Load u1[i] and u2[i], broadcast
    vmovsd  (%r14,%rcx,8), %xmm0   # u1[i]
    movq    0(%rsp), %r10          # u2 pointer
    vmovsd  (%r10,%rcx,8), %xmm1   # u2[i]
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

    # Compute row_ptr = A + i*n
    movq    %rsi, %rax
    movq    %rcx, %r10             # save i
    imulq   %rdi, %r10             # i*n
    addq    %r10, %rax

    # Column loop
    xorl    %r9d, %r9d             # j = 0
.L1_col:
    cmpl    %r8d, %r9d
    jge     .L1_tail

    # Process 4 columns
    vmovupd (%rax,%r9,8), %ymm4     # A[i][j..j+3]
    vmovupd (%r15,%r9,8), %ymm5     # v1[j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    movq    8(%rsp), %r10           # v2 pointer
    vmovupd (%r10,%r9,8), %ymm5     # v2[j..j+3]
    vmulpd  %ymm3, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    vmovupd %ymm4, (%rax,%r9,8)
    addl    $4, %r9d
    jmp     .L1_col

.L1_tail:
    cmpq    %r9, %rdi
    jle     .L1_next

    vmovsd  (%rax,%r9,8), %xmm4
    vmovsd  (%r15,%r9,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    movq    8(%rsp), %r10
    vmovsd  (%r10,%r9,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    vmovsd  %xmm4, (%rax,%r9,8)
    incq    %r9
    jmp     .L1_tail

.L1_next:
    incq    %rcx
    jmp     .L1_row

.L1_end:

    # ---------- STEP 2: x += beta * A^T y ----------
    # For each row r: t = beta*y[r]; for each col c: x[c] += t*A[r][c]
    xorl    %ecx, %ecx             # r = 0
.L2_row:
    cmpq    %rcx, %rdi
    jle     .L2_end

    # t = beta * y[r]
    vmovsd  (%r12,%rcx,8), %xmm0   # y[r]
    vmulsd  %xmm9, %xmm0, %xmm0    # beta * y[r]
    vbroadcastsd %xmm0, %ymm2      # broadcast t

    # row_ptr = A + r*n
    movq    %rsi, %rax
    movq    %rcx, %r10             # save r
    imulq   %rdi, %r10
    addq    %r10, %rax

    # Column loop
    xorl    %r9d, %r9d             # c = 0
.L2_col:
    cmpl    %r8d, %r9d
    jge     .L2_tail

    # x[c..c+3] += t * A[r][c..c+3]
    vmovupd (%rax,%r9,8), %ymm3    # A[r][c..c+3]
    vmovupd (%rbp,%r9,8), %ymm4    # x[c..c+3]
    vmulpd  %ymm2, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rbp,%r9,8)
    addl    $4, %r9d
    jmp     .L2_col

.L2_tail:
    cmpq    %r9, %rdi
    jle     .L2_next

    vmovsd  (%rax,%r9,8), %xmm3    # A[r][c]
    vmovsd  (%rbp,%r9,8), %xmm4    # x[c]
    vmulsd  %xmm2, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbp,%r9,8)
    incq    %r9
    jmp     .L2_tail

.L2_next:
    incq    %rcx
    jmp     .L2_row

.L2_end:

    # ---------- STEP 3: x += z ----------
    xorl    %ecx, %ecx
.L3_loop:
    cmpq    %rcx, %rdi
    jle     .L3_end

    cmpl    %r8d, %ecx
    jge     .L3_tail

    vmovupd (%rbp,%rcx,8), %ymm0
    vmovupd (%r13,%rcx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%rcx,8)
    addl    $4, %ecx
    jmp     .L3_loop

.L3_tail:
    vmovsd  (%rbp,%rcx,8), %xmm0
    vmovsd  (%r13,%rcx,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rcx,8)
    incq    %rcx
    jmp     .L3_loop

.L3_end:

    # ---------- STEP 4: w += alpha * A * x ----------
    xorl    %ecx, %ecx             # i = 0
.L4_row:
    cmpq    %rcx, %rdi
    jle     .L4_end

    # Compute row_ptr = A + i*n
    movq    %rsi, %rax
    movq    %rcx, %r10
    imulq   %rdi, %r10
    movq    %r10, %r11             # save i*n for w indexing
    addq    %r10, %rax

    # Dot product accumulator in xmm0
    vxorpd  %xmm0, %xmm0, %xmm0

    xorl    %r9d, %r9d             # j = 0
.L4_col:
    cmpl    %r8d, %r9d
    jge     .L4_tailvec

    vmovupd (%rax,%r9,8), %ymm1    # A[i][j..j+3]
    vmovupd (%rbp,%r9,8), %ymm2    # x[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0   # accumulate (note: using ymm0, will reduce later)
    addl    $4, %r9d
    jmp     .L4_col

.L4_tailvec:
    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Scalar tail
    cmpq    %r9, %rdi
    jle     .L4_dot_done
.L4_tail:
    vmovsd  (%rax,%r9,8), %xmm1
    vmovsd  (%rbp,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .L4_tail

.L4_dot_done:
    # w[i] += alpha * dot
    vmovsd  (%rbx,%r11,8), %xmm1   # w[i]
    vmulsd  %xmm8, %xmm0, %xmm0    # alpha * dot
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%r11,8)

    incq    %rcx                   # i++
    jmp     .L4_row

.L4_end:

    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gemver, .-gemver
