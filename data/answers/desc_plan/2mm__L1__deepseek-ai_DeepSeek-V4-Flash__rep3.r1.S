.globl mm2
.text

mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy runtime dimensions to callee-saved regs
    movq %rdi, %r12            # ni
    movq %rsi, %r13            # nj
    movq %rdx, %r14            # nk
    movq %rcx, %r15            # nl

    # Pointers:
    # tmp in r8 (already)
    # A in r9 (already passed)
    # B, C, D on stack at 8(%rsp), 16(%rsp), 24(%rsp) before pushes.
    # After pushing 6 registers, the stack pointer has moved down 48 bytes.
    # The original stack offsets become 8+48=56(%rsp), 16+48=64(%rsp), 24+48=72(%rsp).
    # Load them before we overwrite r9/r10.
    movq 8(%rsp), %r9          # B (original offset 8)
    movq 16(%rsp), %r10        # C (original offset 16)
    movq 24(%rsp), %r11        # D (original offset 24)
    # But we already pushed, so actually stack offsets are now 56,64,72.
    # I'll just reload from the new offsets.
    # Safer: reload after pushes using offsets 56,64,72.
    # Let's undo the previous loads and do it properly.
    # Actually B is at 8(%rsp) before pushes; after pushes it's at 8+48=56(%rsp).
    movq 56(%rsp), %rbp        # B
    movq 64(%rsp), %r9         # C
    movq 72(%rsp), %r10        # D

    # Now set A base in rbx (since r9 is used for C)
    movq %r9, %rbx             # keep A? Wait: r9 originally held A, but we moved C into r9. We need A separately.
    # Let's reorder: we have r9 as A originally. We need to save A somewhere, e.g. rdi is not preserved, so use rbx.
    # We already pushed rbx, so we can use it. Let's reload from the original registers before they were clobbered.
    # Actually we haven't clobbered r9 yet? We did movq 56(%rsp), %r9 which overwrote r9 (which held A). That's bad.
    # We need to save A first. Let's fix by loading stack args into rbp, r9, r10 but also preserve original A from r9.
    # Better approach: load stack args into rbp, rcx, rdx (scratch) first, then move.
    # We'll start over with the stack loads.

    # Since we've already pushed, let's reload properly:
    # We have original A in r9 (still there, we didn't touch it yet because we loaded C into r9 after the push? Actually we did load C into r9).
    # Let's just do a clean sequence.

    # At entry:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
    # r8=tmp, r9=A, stack[8]=B, stack[16]=C, stack[24]=D

    # After pushing 6 regs, stack pointer is %rsp-48.
    # So stack[8] is at 8+48=56(%rsp), stack[16] at 64(%rsp), stack[24] at 72(%rsp).

    # We'll move A to rbx, B to rbp, C to r9, D to r10.
    movq %r9, %rbx             # A
    movq 56(%rsp), %rbp        # B
    movq 64(%rsp), %r9         # C
    movq 72(%rsp), %r10        # D

    # Now we have:
    # r12=ni, r13=nj, r14=nk, r15=nl
    # rbx=A, rbp=B, r8=tmp, r9=C, r10=D

    # Broadcast alpha and beta to ymm registers.
    # We'll use ymm2 = alpha (4 doubles), ymm3 = beta (4 doubles).
    # We can broadcast from memory by storing alpha/beta to stack temporarily.
    subq $64, %rsp             # allocate 64 bytes for temp storage (we'll use 16 for alpha, 16 for beta)
    vmovsd %xmm0, 0(%rsp)      # store alpha
    vmovsd %xmm1, 8(%rsp)      # store beta
    vbroadcastsd 0(%rsp), %ymm2  # alpha broadcast to ymm2
    vbroadcastsd 8(%rsp), %ymm3  # beta broadcast to ymm3

    # =============================================
    # Phase 1: tmp = alpha * (A * B)
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # We use 4-wide vectorization over j.
    # Outer loop over i, middle loop over j blocks of 4, inner loop over k.

    xorq %r12, %r12? Actually r12 holds ni, we'll use another register for i. Use r11 as i.
    xorq %r11, %r11            # i = 0
.L_i_loop_1:
    cmpq %r12, %r11
    jge .L_end_i_1

    # Compute tmp row start: tmp + i*nj*8
    movq %r11, %rax
    imulq %r13, %rax           # i*nj
    leaq (%r8,%rax,8), %rcx    # rcx = &tmp[i][0]

    # Compute A row start: A + i*nk*8
    movq %r11, %rax
    imulq %r14, %rax           # i*nk
    leaq (%rbx,%rax,8), %rdx   # rdx = &A[i][0]

    # j loop
    xorq %rsi, %rsi            # j = 0
.L_j_loop_1:
    # Check if nj - j >= 4
    movq %r13, %rax
    subq %rsi, %rax
    cmpq $4, %rax
    jl .L_tail_1

    # Initialize 4 accumulators to zero in ymm4 (4 doubles)
    vxorpd %ymm4, %ymm4, %ymm4

    # k loop
    xorq %rdi, %rdi            # k = 0 (we can use rdi since ni saved in r12)
.L_k_loop_1:
    cmpq %r14, %rdi
    jge .L_end_k_1

    # Load A[i][k] scalar
    vmovsd (%rdx,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0  # broadcast to 4 lanes

    # Compute B row base: B + k*nj*8
    movq %rdi, %rax
    imulq %r13, %rax           # k*nj
    leaq (%rbp,%rax,8), %r9    # r9 = &B[k][0]

    # Load 4 doubles from B[k][j..j+3]
    vmovupd (%r9,%rsi,8), %ymm5

    # FMA: ymm4 += ymm0 * ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm4

    incq %rdi
    jmp .L_k_loop_1
.L_end_k_1:

    # Multiply accumulator by alpha (already in ymm2)
    vmulpd %ymm2, %ymm4, %ymm4

    # Store to tmp[i][j..j+3]
    vmovupd %ymm4, (%rcx,%rsi,8)

    # Next j block
    addq $4, %rsi
    jmp .L_j_loop_1

.L_tail_1:
    # Scalar tail for remaining j (1 to 3 columns)
.L_tail_loop_1:
    cmpq %r13, %rsi
    jge .L_end_tail_1

    # zero scalar accumulator in xmm4 (we'll use xmm4)
    vxorpd %xmm4, %xmm4, %xmm4

    # k loop
    xorq %rdi, %rdi
.L_tail_k_1:
    cmpq %r14, %rdi
    jge .L_end_tail_k_1

    vmovsd (%rdx,%rdi,8), %xmm0      # A[i][k]
    movq %rdi, %rax
    imulq %r13, %rax
    leaq (%rbp,%rax,8), %r9
    vmovsd (%r9,%rsi,8), %xmm1        # B[k][j]
    vmulsd %xmm0, %xmm1, %xmm0        # product
    vaddsd %xmm0, %xmm4, %xmm4        # accumulate

    incq %rdi
    jmp .L_tail_k_1
.L_end_tail_k_1:

    vmovsd %xmm0, %xmm4               # (we already have sum in xmm4)
    vmulsd %xmm2, %xmm4, %xmm4        # multiply by alpha (xmm2 is low 64 bits of ymm2)
    vmovsd %xmm4, (%rcx,%rsi,8)       # store

    incq %rsi
    jmp .L_tail_loop_1
.L_end_tail_1:

    # Next i
    incq %r11
    jmp .L_i_loop_1
.L_end_i_1:

    # =============================================
    # Phase 2: D = beta*D + tmp*C
    # D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
    # Loop over i, j (vector over j), k.

    xorq %r11, %r11            # i = 0
.L_i_loop_2:
    cmpq %r12, %r11
    jge .L_end_i_2

    # tmp row start: tmp + i*nj*8
    movq %r11, %rax
    imulq %r13, %rax
    leaq (%r8,%rax,8), %rdx    # rdx = &tmp[i][0]

    # D row start: D + i*nl*8
    movq %r11, %rax
    imulq %r15, %rax
    leaq (%r10,%rax,8), %rcx   # rcx = &D[i][0]

    # j loop
    xorq %rsi, %rsi            # j = 0
.L_j_loop_2:
    # check nl - j >= 4
    movq %r15, %rax
    subq %rsi, %rax
    cmpq $4, %rax
    jl .L_tail_2

    # zero ymm4 accumulator
    vxorpd %ymm4, %ymm4, %ymm4

    # k loop (over nj)
    xorq %rdi, %rdi            # k = 0
.L_k_loop_2:
    cmpq %r13, %rdi
    jge .L_end_k_2

    # load tmp[i][k] scalar
    vmovsd (%rdx,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # C row base: C + k*nl*8
    movq %rdi, %rax
    imulq %r15, %rax
    leaq (%r9,%rax,8), %r10    # (temporary use r10, we have D in r10? we'll save D elsewhere)
    # Actually we need C base in r9, and we clobber r10 with C row. We'll save D to rbp? But rbp holds B. Let's save D in rbx? rbx holds A. We'll just use a scratch register like rbx? But we have rbx=A. We'll store D on stack or use r8? r8 is tmp. Let's use r11 as scratch? r11 is i. We can use rdx/rax.
    # Better: keep D in r10, but for C row we'll use a different register, e.g., rsi? but rsi is j. Use rcx? rcx is D row. Use rax? We'll compute C row address into rax.
    movq %rdi, %rax
    imulq %r15, %rax
    leaq (%r9,%rax,8), %rax    # rax = &C[k][0]
    vmovupd (%rax,%rsi,8), %ymm5

    vfmadd231pd %ymm0, %ymm5, %ymm4

    incq %rdi
    jmp .L_k_loop_2
.L_end_k_2:

    # Now ymm4 = sum_k tmp[i][k]*C[k][j..j+3]
    # Load D[i][j..j+3]
    vmovupd (%rcx,%rsi,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5    # beta*D
    vaddpd %ymm4, %ymm5, %ymm4    # sum + beta*D

    vmovupd %ymm4, (%rcx,%rsi,8)

    addq $4, %rsi
    jmp .L_j_loop_2

.L_tail_2:
    # scalar tail for nl%4
.L_tail_loop_2:
    cmpq %r15, %rsi
    jge .L_end_tail_2

    vxorpd %xmm4, %xmm4, %xmm4

    xorq %rdi, %rdi
.L_tail_k_2:
    cmpq %r13, %rdi
    jge .L_end_tail_k_2

    vmovsd (%rdx,%rdi,8), %xmm0      # tmp[i][k]
    movq %rdi, %rax
    imulq %r15, %rax
    leaq (%r9,%rax,8), %rax
    vmovsd (%rax,%rsi,8), %xmm1      # C[k][j]
    vmulsd %xmm0, %xmm1, %xmm0
    vaddsd %xmm0, %xmm4, %xmm4

    incq %rdi
    jmp .L_tail_k_2
.L_end_tail_k_2:

    # compute beta*D[i][j] + sum
    vmovsd (%rcx,%rsi,8), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0       # beta*D
    vaddsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rsi,8)

    incq %rsi
    jmp .L_tail_loop_2
.L_end_tail_2:

    incq %r11
    jmp .L_i_loop_2
.L_end_i_2:

    # Restore stack and registers
    addq $64, %rsp              # remove our temp storage
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
