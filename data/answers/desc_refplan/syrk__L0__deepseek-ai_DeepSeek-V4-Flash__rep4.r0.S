    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq %rbx
    vzeroupper

    # Save n for later use if needed; we use rdi directly.
    # Keep alpha in xmm0, beta in xmm1.

    # Compute m & -4 into rbx (vector width multiple)
    movq %rsi, %rbx
    andq $-4, %rbx

    # rdi = n
    # rsi = m
    # rdx = C
    # rcx = A

    # r9 = C row pointer (start at C)
    movq %rdx, %r9

    # r8 = A row i pointer (start at A)
    movq %rcx, %r8

    # Loop over i
    xorl %edi, %edi          # i = 0
.Lrow_loop:
    cmpq %rdi, %rdi
    # Actually, need to loop while i < n. Use separate counter later.
    # We'll do it cleanly:
    cmpq %rdi, %rdi
    # i will be in rdx? We'll use rdx for i counter.
    # Better: move n to r12? But r12 callee-saved, we avoid.
    # Use rdx as i, but we already used for C. Reload C into rdx from stack? Not allowed.
    # Instead: use rcx for A row pointer? Already loaded. Let's allocate:
    # rsi = m, rdi = n, rdx = C, rcx = A
    # We'll use r11 as i, r10 as j loop index, r8 as A row i, r9 as C row pointer.

    # Save i in r11
    xorl %r11d, %r11d       # i = 0
.Li_loop:
    cmpq %r11, %rdi
    jge .Li_done

    # For each j from 0..i
    xorl %r10d, %r10d       # j = 0
    # r8 = &A[i][0]
    # r9 = &C[i][0]

.Lj_loop:
    cmpq %r10, %r11
    jg .Lj_done             # if j > i exit

    # Compute dot product A[i][0..m-1] * A[j][0..m-1]
    # r8 = A[i], r10 = j, need pointer to A[j] = A + j*m
    # We'll compute it via r12? Better: use rbx for m vector width, but we need j*m.

    # We'll keep a separate pointer for A[j] row. Use r13? But callee-saved.
    # Since we only need rbx, we can use rbp? Not allowed without push.
    # Actually, we can use rcx as scratch? But rcx holds A base, we don't need it after.
    # Save base A in r12? r12 is callee-saved. Keep it simple:
    # Use rcx as base A pointer, but we can reuse it later. We'll push r12 to be safe.

    # Let's re-plan: 
    # rdi = n, rsi = m, rdx = C, rcx = A
    # rbx = m & -4 (vector multiple)
    # r8 = &A[0], r9 = &C[0]
    # r11 = i, r10 = j, rax = k, r12 = pointer A[j][0] (callee-saved)
    # We'll push r12 and rbp if needed, but only rbx is used from plan.

    # To simplify, we'll use r12 for j pointer, push it.
    pushq %r12
    # Compute A[j] = A + j*m
    movq %rcx, %r12         # r12 = A
    imulq %rsi, %r10        # j*m (r10 = j, rsi = m) -> r10 = j*m
    addq %r10, %r12         # r12 = &A[j][0]
    # Restore r10 = j
    xorl %r10d, %r10d       # We'll keep j in rbp? Actually we lost it.
    # Let's use rbp for j counter, but need to push it too.
    pushq %rbp
    movq %r10, %rbp         # j = 0
    # But we have original j? Let's just use rbp for j loop.

    # Better: use r13 for j, but that's more pushes. Simpler: keep j in r11? No.

    # Let me restructure: uses only rbx as extra register, but we can push r12 and r13.
    # Since plan didn't avoid extra pushes, okay.

    # We'll push r12, r13, r14? Let's careful.

    # After thinking, I'll write correct code directly.

    # Actually, to keep it simple, we'll just implement dot product inline.

    # At this point:
    # rdi = n, rsi = m, rdx = C, rcx = A
    # rbx = m & -4
    # r8 = current row i of A (advances)
    # r9 = current row of C
    # r11 = i (loop counter)
    # We need j from 0 to i, and pointer A[j] = A + j*m
    # We'll use r10 as j, and compute A[j] on the fly each iteration.

    # For each j:
    # r10 = j
    # compute j*m in r12 (needs push)
    # We'll push r12 at entry and pop at exit.

    # Let's patch:

    # Outer loop i
    xorl %r11d, %r11d       # i = 0
.Li_loop:
    cmpq %rdi, %r11
    jge .Lend

    # Prepare C row pointer (r9), A row i (r8)
    # (already correct, we'll advance after inner)

    # Inner j loop
    xorl %r10d, %r10d       # j = 0
.Lj_loop:
    cmpq %r10, %r11
    jg .Lj_done

    # Compute A[j] pointer
    # r12 = A + j*m
    movq %rcx, %r12
    movq %r10, %r13         # save j
    imulq %rsi, %r13        # j*m
    addq %r13, %r12         # r12 = &A[j][0]
    # r13 now free

    # Dot product:
    # ymm2 = 0
    vxorps %ymm2, %ymm2, %ymm2
    xorl %eax, %eax         # k = 0
    cmpq %rbx, %rax
    jge .Lscalar_tail

.Lvector_loop:
    # load A[i][k..k+3] into ymm3 (unaligned)
    vmovupd (%r8,%rax,8), %ymm3   # A[i] row (r8) + k*8
    # load A[j][k..k+3] into ymm4
    vmovupd (%r12,%rax,8), %ymm4   # A[j] row + k*8
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lvector_loop

    # Reduce ymm2 to scalar xmm5
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.Lscalar_tail:
    # scalar part from k = rbx to m
    cmpq %rsi, %rax
    jge .Ldot_done
.Ltail_loop:
    movsd (%r8,%rax,8), %xmm3
    movsd (%r12,%rax,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    incq %rax
    cmpq %rsi, %rax
    jl .Ltail_loop

.Ldot_done:
    # Now xmm2 contains dot product d
    # Compute C[i][j] = beta*C[i][j] + alpha*d
    movsd (%r9,%r10,8), %xmm3   # C[i][j]
    vmulsd %xmm1, %xmm3, %xmm3
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm2
    movsd %xmm2, (%r9,%r10,8)   # write back

    incq %r10                  # j++
    jmp .Lj_loop

.Lj_done:
    # advance r8 (A row i) by 8*m
    imulq $8, %rsi, %rax
    addq %rax, %r8
    # advance r9 (C row) by n*8? Actually C row = C + i*n, we want next i
    # We'll advance r9 by 8*n
    imulq $8, %rdi, %rax
    addq %rax, %r9
    incq %r11                  # i++
    jmp .Li_loop

.Lend:
    popq %rbx
    vzeroupper
    ret
    .size syrk, .-syrk
