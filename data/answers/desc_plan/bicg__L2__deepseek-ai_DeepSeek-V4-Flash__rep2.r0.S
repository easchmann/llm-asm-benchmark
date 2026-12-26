    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %rbx          # m
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A
    movq %rcx, %r14          # s
    movq %r8, %r15           # q already in r8? No, save it
    movq %r9, %r14           # p (overwrite s? No, save properly)

    # Reload original registers from stack if needed, but we have:
    # rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p
    # Save p in r14 was wrong – we need p separately. Let's redo:

    # Actually we have:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # We'll save all in callee-saved:
    movq %rdi, %rbx          # m
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A
    movq %rcx, %r14          # s
    movq %r8, %r15           # q
    # p is in r9 – save to stack or another register
    # We'll use caller-saved for p, but it's overwritten. Better save it on stack.
    pushq %r9               # p on stack at 0(%rsp) now (after pushes)
    # Note: rbp + 16 is original stack, but we pushed rbp then 5 regs then r9 => offset:
    # rbp = rsp0+8, after push rbp: rsp = rsp0-8, rbp = rsp0
    # then push rbx: rsp = rsp0-16
    # push r12: rsp = rsp0-24
    # push r13: rsp = rsp0-32
    # push r14: rsp = rsp0-40
    # push r15: rsp = rsp0-48
    # push r9:  rsp = rsp0-56
    # So p is at (rbp - 56) but we'll just pop it later.

    # Actually simpler: we'll reload p from stack when needed.

    # ============ Part 1: Compute q = A * p (length n) ============
    # for (i=0; i<n; i++) {
    #   row_ptr = A + i*m*8
    #   sum = 0
    #   for (j=0; j<m; j++) sum += A[i*m+j] * p[j]
    #   q[i] = sum
    # }

    xorq %r8, %r8            # i = 0  (r8 used as index i)
.Lq_outer_loop:
    cmpq %r12, %r8           # i < n?
    jge .Lq_done

    # Compute row_ptr = A + i*m*8
    movq %r13, %rax          # row_ptr = A
    movq %r8, %rcx           # i
    imulq %rbx, %rcx         # i*m
    shlq $3, %rcx            # i*m*8
    addq %rcx, %rax          # row_ptr = A + i*m*8

    # Load p pointer from stack (saved earlier)
    # p is at 0(%rsp) currently? Yes we pushed it, it's at (%rsp)
    movq (%rsp), %rdx        # p

    # Initialize accumulators to 0
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # j = 0
    xorl %ecx, %ecx          # j = 0 (use ecx)

    # Check if m >= 4 for vector loop
    movq %rbx, %rsi          # m
    subq $4, %rsi            # m-4
    cmpq %rcx, %rsi          # if (j <= m-4) i.e., j+4 <= m
    jl .Lq_scalar_tail

.Lq_vector_loop:
    cmpq %rsi, %rcx          # j <= m-4?
    jg .Lq_scalar_tail

    # Load 4 doubles from row_ptr (contiguous)
    vmovupd (%rax,%rcx,8), %ymm4       # A[i*m+j] .. A[i*m+j+3]

    # Load 4 doubles from p
    vmovupd (%rdx,%rcx,8), %ymm5       # p[j] .. p[j+3]

    # Multiply and add to accumulators (unroll: use 4 separate acumms)
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0

    # Try to unroll more? For simplicity, just one vector per iteration.
    # Actually we can do 4 vectors per iteration for better unrolling, but keep simple.

    addq $4, %rcx            # j += 4
    jmp .Lq_vector_loop

.Lq_scalar_tail:
    # Process remaining elements (j < m)
    cmpq %rbx, %rcx          # j < m?
    jge .Lq_store

.Lq_scalar_loop:
    # load A[i*m+j] and p[j], multiply and add scalar
    vmovsd (%rax,%rcx,8), %xmm4
    vmovsd (%rdx,%rcx,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm6
    vaddsd %xmm6, %xmm0, %xmm0   # add to low part of ymm0 (but we want full sum later)
    # Better: use scalar accumulator in xmm7
    # Actually we'll sum all with vhaddpd at end. Let's keep scalar separate.
    incq %rcx
    cmpq %rbx, %rcx
    jl .Lq_scalar_loop

.Lq_store:
    # Horizontal sum of ymm0 (four doubles) + scalar tail sum
    # We'll use ymm0 for vector sum, ymm7 for scalar tail.
    # But we didn't use separate scalar accumulator. Let's redo:

    # Actually plan is fine: we used ymm0 accumulate all. At end we do horizontal sum.
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0   # now low 64-bit contains sum

    # Also add scalar tail contributions: we added to ymm0 low part, so okay.
    # But scalar tail added to low 64-bit only, which is fine if we do horizontal sum first.

    # Store sum to q[i]
    movq %r15, %rcx          # q pointer
    vmovsd %xmm0, (%rcx,%r8,8)     # q[i] = sum

    incq %r8                 # i++
    jmp .Lq_outer_loop

.Lq_done:

    # ============ Part 2: Compute s = A^T * r (length m) ============
    # for (j=0; j+4<=m; j+=4) {
    #   acc0..acc3 = 0
    #   for (i=0; i<n; i++) {
    #      base = A + i*m*8
    #      acc0 += base[0]*r[i]
    #      acc1 += base[1]*r[i]
    #      acc2 += base[2]*r[i]
    #      acc3 += base[3]*r[i]
    #   }
    #   s[j..j+3] = acc0..acc3
    # }
    # Tail: scalar for j >= m-4

    # Load r pointer from stack? r is not saved yet. We'll get it from stack later.
    # Actually we have r argument on stack at original 8(%rbp) before we pushed stuff.
    # But we pushed 6 regs + rbp, so original stack offset = 8(%rbp) still works.
    # Let's load r pointer now.
    movq 8(%rbp), %rax       # r (since first arg after return address is at rbp+8)
    # But rbp is original after push rbp? Let's check:
    # entry: rsp = S0, rbp = old
    # push rbp: rsp = S0-8, rbp = old (still)
    # mov rsp, rbp => rbp = S0-8
    # then pushes: rbx,r12,r13,r14,r15, then push r9 gave extra.
    # So memory at rbp+8 = original return address? Actually rbp+8 = old return address.
    # No, the original stack had: [return addr][arg1][arg2]...
    # After push rbp, rbp points to old rbp. So rbp+8 = return address.
    # rbp+16 = first argument (m), rbp+24 = n, rbp+32 = A, rbp+40 = s, rbp+48 = q, rbp+56 = p, rbp+64 = r.
    # But we have p on stack too. Let's not rely on stack for r – we'll load from rbp+64.
    movq 64(%rbp), %rax      # r pointer

    # Use r12 = n, r13 = A, rbx = m, r14 = s, r15 = q
    # We need r pointer – use caller-saved for now.

    # Initially j = 0
    xorq %rcx, %rcx          # j = 0

    # Check if m >= 4
    movq %rbx, %rsi
    subq $4, %rsi            # m-4
    cmpq %rsi, %rcx          # j <= m-4?
    jg .Ls_scalar_tail_start

.Ls_vector_outer:
    # acc0..acc3 = 0 (use ymm0-ymm3 as accumulators)
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # i = 0
    xorq %r8, %r8            # i = 0

.Ls_vector_inner:
    cmpq %r12, %r8           # i < n?
    jge .Ls_vector_store

    # base = A + i*m*8
    movq %r13, %rdx          # A
    movq %r8, %rdi           # i
    imulq %rbx, %rdi         # i*m
    shlq $3, %rdi            # i*m*8
    addq %rdi, %rdx          # base = A + i*m*8

    # Load A[i*m+j], A[i*m+j+1], A[i*m+j+2], A[i*m+j+3]
    vmovupd (%rdx,%rcx,8), %ymm4       # 4 doubles

    # Load r[i]
    movq %rax, %rdi          # r pointer
    vmovsd (%rdi,%r8,8), %xmm5         # r[i]
    vbroadcastsd %xmm5, %ymm5          # broadcast r[i] to all lanes

    # Multiply and add to accumulators (use 4 separate accums for better ILP)
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0
    # We could unroll more but keep simple

    incq %r8                  # i++
    jmp .Ls_vector_inner

.Ls_vector_store:
    # Store acc0..acc3 to s[j..j+3]
    movq %r14, %rdi          # s pointer
    vmovupd %ymm0, (%rdi,%rcx,8)      # s[j..j+3] = acc (all four)

    addq $4, %rcx            # j += 4
    cmpq %rsi, %rcx          # j <= m-4?
    jle .Ls_vector_outer
    jmp .Ls_scalar_tail_start

.Ls_scalar_tail_start:
    # scalar tail for j < m
    # j is already in rcx
.Ls_scalar_outer:
    cmpq %rbx, %rcx          # j < m?
    jge .Ls_done

    # acc = 0
    vxorpd %xmm0, %xmm0, %xmm0

    # i = 0
    xorq %r8, %r8

.Ls_scalar_inner:
    cmpq %r12, %r8           # i < n?
    jge .Ls_scalar_store

    # base = A + i*m*8
    movq %r13, %rdx
    movq %r8, %rdi
    imulq %rbx, %rdi
    shlq $3, %rdi
    addq %rdi, %rdx

    # load A[i*m+j]
    vmovsd (%rdx,%rcx,8), %xmm1

    # load r[i]
    movq %rax, %rdi
    vmovsd (%rdi,%r8,8), %xmm2

    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r8
    jmp .Ls_scalar_inner

.Ls_scalar_store:
    movq %r14, %rdi
    vmovsd %xmm0, (%rdi,%rcx,8)       # s[j] = acc

    incq %rcx
    jmp .Ls_scalar_outer

.Ls_done:

    # Restore registers and return
    popq %r9                # remove p from stack (we don't need it)
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
