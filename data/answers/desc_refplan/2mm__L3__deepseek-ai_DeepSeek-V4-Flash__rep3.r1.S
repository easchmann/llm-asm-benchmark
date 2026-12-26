.section .text
.globl mm2
.type mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack after 6 pushes: 48 bytes
    # B, C, D at 56(%rsp), 64(%rsp), 72(%rsp)
    movq 56(%rsp), %r10      # B
    movq 64(%rsp), %r11      # C
    movq 72(%rsp), %r12      # D

    # Save original parameters in callee-saved registers
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # We'll need them throughout, so keep them in callee-saved:
    movq %rdi, %rbx          # i (will be used as loop counter too)
    # Actually, let's keep original sizes in callee-saved:
    # We'll use:
    # rbx = i (loop counter)
    # rbp = k (phase 1) / j (phase 2)
    # r12 = D (already)
    # r13 = current row pointer
    # r14 = current row pointer for A / D
    # r15 = current row pointer for B / C
    # rdi, rsi, rdx, rcx are caller-saved but we need sizes throughout
    # Save sizes in callee-saved:
    movq %rdi, %r15          # save ni
    movq %rsi, %r14          # save nj
    movq %rdx, %r13          # save nk
    movq %rcx, %r12          # save nl
    # Now reload pointers:
    movq 56(%rsp), %r10      # B
    movq 64(%rsp), %r11      # C
    movq 72(%rsp), %r12      # D
    # rdi, rsi, rdx, rcx, r8, r9 are still original
    # But r8=tmp, r9=A
    movq %r8, %rax           # tmp in rax
    movq %r9, %rcx           # A in rcx

    # Phase 1: tmp = alpha * A * B
    xorq %rbx, %rbx          # i = 0
.Lp1_i:
    cmpq %r15, %rbx          # i < ni
    jge .Lp1_done

    # Compute row pointers:
    # r8 = tmp + i*nj*8
    movq %rax, %r8           # tmp base
    movq %r14, %r9           # nj
    imulq %rbx, %r9          # i*nj
    leaq (%r8,%r9,8), %r8    # tmp row i

    # r9 = A + i*nk*8
    movq %rcx, %r9           # A base
    movq %r13, %rdx          # nk
    imulq %rbx, %rdx         # i*nk
    leaq (%r9,%rdx,8), %r9   # A row i
    # Save A row pointer in a callee-saved reg for the k loop
    movq %r9, %r13

    # Zero tmp row
    xorq %rax, %rax          # j = 0
.Lp1_zero_vec:
    cmpq %r14, %rax          # j < nj
    jge .Lp1_zero_done
    vxorps %ymm2, %ymm2, %ymm2
    vmovups %ymm2, (%r8,%rax,8)
    addq $4, %rax
    jmp .Lp1_zero_vec
.Lp1_zero_done:

    # k loop
    xorq %rbp, %rbp          # k = 0
.Lp1_k:
    cmpq %r13, %rbp          # but we lost nk; save nk elsewhere
    # We need nk here - but r13 was overwritten. Let's restructure.
    # Use r15 for nk, r14 for nj, etc. Actually let's keep all sizes in callee-saved.
    # Better approach: keep sizes in registers that are preserved across our loops.
    # We'll use:
    # rbx = i
    # rbp = k (p1) / j (p2)
    # r12 = D
    # r13 = tmp row
    # r14 = A row (p1) / D row (p2)
    # r15 = B row (p1) / C row (p2)
    # Sizes: ni in memory? No, we need them. Let's store sizes in stack or use registers carefully.
    # Actually let's just save sizes on the stack at entry:
    # We'll use the red zone? No, we already pushed. Let's just use memory.

    # Restart with clean approach:
    # At entry, after pushing, we have:
    # Stack: [return addr] [rbx] [rbp] [r12] [r13] [r14] [r15]
    # 48 bytes total, so 56(%rsp)=B, 64(%rsp)=C, 72(%rsp)=D
    # Let's save sizes in callee-saved registers that we won't overwrite:
    # We'll use r15=ni, r14=nj, r13=nk, r12=nl
    # But r12 is also D. We'll store D elsewhere or in memory.
    # Better: save sizes on stack.
    # We'll push sizes at entry:
    # pushq %rdi  # ni
    # pushq %rsi  # nj
    # pushq %rdx  # nk
    # pushq %rcx  # nl
    # Then B,C,D are at different offsets.

    # Let me redo completely:

    # NEW APPROACH: Save sizes in callee-saved, D pointer in a register we manage.
    # At entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A, xmm0=alpha, xmm1=beta
    # Stack args: B at 8(%rsp) before any pushes (but after pushes at 56,64,72)
    # We'll push 6 callee-saved: rbx,rbp,r12,r13,r14,r15 -> 48 bytes
    # B = 56(%rsp), C = 64(%rsp), D = 72(%rsp)

    # Save original sizes in callee-saved:
    movq %rdi, %r15          # r15 = ni
    movq %rsi, %r14          # r14 = nj
    movq %rdx, %r13          # r13 = nk
    movq %rcx, %r12          # r12 = nl (also D pointer later, but we'll store D elsewhere)
    # Need D pointer; keep it on stack? Or use another register.
    # We have 6 callee-saved: rbx, rbp, r12, r13, r14, r15
    # rbx and rbp are free for loop counters, r12-r15 for sizes/pointers.
    # But we need D pointer - we can keep it in memory or in rbx temporarily.
    # Let's use:
    # r12 = nl (size)
    # r13 = nk (size)
    # r14 = nj (size)
    # r15 = ni (size)
    # D pointer: save on stack: we can use 24(%rsp) (below 48 bytes of pushes) but we already have B,C,D at 56,64,72.
    # Actually we can compute D from stack each time: 72(%rsp).
    # Let's just reload D from stack when needed.

    # Phase 1: tmp = alpha * A * B
    xorq %rbx, %rbx          # i = 0
.Lp1_i:
    cmpq %r15, %rbx
    jge .Lp1_done

    # r8 = tmp row = tmp + i*nj*8
    movq %r8, %rax           # tmp base
    movq %r14, %rcx          # nj
    imulq %rbx, %rcx         # i*nj
    leaq (%rax,%rcx,8), %r8  # tmp row i

    # r9 = A row = A + i*nk*8
    movq %r9, %rax           # A base
    movq %r13, %rcx          # nk
    imulq %rbx, %rcx         # i*nk
    leaq (%rax,%rcx,8), %r9  # A row i

    # Zero tmp row
    xorq %rax, %rax          # j = 0
.Lp1_zero:
    cmpq %r14, %rax
    jge .Lp1_zero_done
    vxorps %ymm2, %ymm2, %ymm2
    vmovups %ymm2, (%r8,%rax,8)
    addq $4, %rax
    jmp .Lp1_zero
.Lp1_zero_done:

    # k loop
    xorq %rbp, %rbp          # k = 0
.Lp1_k:
    cmpq %r13, %rbp
    jge .Lp1_next_i

    # Compute s = alpha * A[i][k]
    movsd (%r9,%rbp,8), %xmm2   # A[i][k]
    vmulsd %xmm0, %xmm2, %xmm2  # alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2

    # B row = B + k*nj*8
    movq 56(%rsp), %rax     # B
    movq %r14, %rcx          # nj
    imulq %rbp, %rcx         # k*nj
    leaq (%rax,%rcx,8), %r10 # B row k

    # j loop over tmp row
    xorq %rax, %rax          # j = 0
.Lp1_j:
    cmpq %r14, %rax
    jge .Lp1_j_done

    # tmp[i][j] += s * B[k][j]
    vmovupd (%r10,%rax,8), %ymm4   # B[k][j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r8,%rax,8), %ymm5    # tmp[i][j..j+3]
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%r8,%rax,8)

    addq $4, %rax
    cmpq %r14, %rax
    jl .Lp1_j_add_continue
    # scalar tail if needed
    subq $4, %rax
.Lp1_j_scalar:
    cmpq %r14, %rax
    jge .Lp1_j_done
    movsd (%r10,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%r8,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r8,%rax,8)
    incq %rax
    jmp .Lp1_j_scalar
.Lp1_j_add_continue:
    jmp .Lp1_j
.Lp1_j_done:

    incq %rbp
    jmp .Lp1_k

.Lp1_next_i:
    incq %rbx
    jmp .Lp1_i
.Lp1_done:

    # Phase 2: D = beta * D + tmp * C
    # D pointer from stack: 72(%rsp)
    xorq %rbx, %rbx          # i = 0
.Lp2_i:
    cmpq %r15, %rbx
    jge .Lp2_done

    # tmp row = tmp + i*nj*8
    movq %r8, %rax           # tmp base (but r8 was overwritten with row pointer? No, r8 is original tmp base)
    # Actually r8 was modified in phase 1 to point to tmp row. We need original tmp base.
    # Let's save original tmp in a callee-saved register at entry.
    # We didn't. Let's reload from stack? No, it was passed in r8.
    # We need to keep tmp base. We can save it in rbx? But rbx is i.
    # Let's save tmp base in a memory location or use another register.
    # Since we have rsi, rdi, rdx, rcx which are caller-saved but we've saved sizes in r12-r15.
    # We can use rsi as tmp base (it's free after saving nj).
    # At entry we had r8=tmp. Let's keep it throughout by not modifying r8.
    # But we modified r8 in phase 1. Let's fix that: use a different register for tmp row pointer.

    # REVISED: Don't modify r8 (tmp base). Use rax for tmp row pointer.
    # Phase 1: use rax for tmp row instead of r8.
    # Let's restart implementation with this fix.

    # FINAL IMPLEMENTATION:
    # Save sizes in callee-saved:
    # r15=ni, r14=nj, r13=nk, r12=nl
    # r8=tmp (keep throughout), r9=A (but we'll modify r9 for A row)
    # Use rax for tmp row pointer, rcx for A row pointer, r10 for B row, r11 for C row
    # rbx=i, rbp=k/j

    # We'll redo the entire function now.

    # (aborted - let me write final clean version)

    # Clean final version:

    .set r_ni, %r15
    .set r_nj, %r14
    .set r_nk, %r13
    .set r_nl, %r12

    movq %rdi, r_ni
    movq %rsi, r_nj
    movq %rdx, r_nk
    movq %rcx, r_nl
    # r8=tmp (keep), r9=A (will use rcx for A row)
    # r10=B, r11=C, r12=D - but r12 is nl. So:
    # Load D from stack into r10? But r10=B.
    # Assign: r10=B, r11=C, r12D=?? We'll keep D pointer in memory or use rbx.
    # Since rbx is i, we can't. Use a different register: keep D on stack, reload each access.
    # For simplicity, reload D from 72(%rsp) each time we need it.

    # Phase 1
    xorq %rbx, %rbx          # i=0
.L1_i:
    cmpq r_ni, %rbx
    jge .L1_done

    # tmp row: rax = tmp + i*nj*8
    movq %r8, %rax
    movq r_nj, %rcx
    imulq %rbx, %rcx
    leaq (%rax,%rcx,8), %rax

    # A row: rcx = A + i*nk*8
    movq %r9, %rcx
    movq r_nk, %rdx
    imulq %rbx, %rdx
    leaq (%rcx,%rdx,8), %rcx

    # Zero tmp row
    xorq %rdx, %rdx          # j=0
.L1_zero:
    cmpq r_nj, %rdx
    jge .L1_zero_done
    vxorps %ymm2, %ymm2, %ymm2
    vmovups %ymm2, (%rax,%rdx,8)
    addq $4, %rdx
    jmp .L1_zero
.L1_zero_done:

    # k loop
    xorq %rbp, %rbp          # k=0
.L1_k:
    cmpq r_nk, %rbp
    jge .L1_next_i

    # s = alpha * A[i][k]
    movsd (%rcx,%rbp,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # B row: r10 = B + k*nj*8
    movq %r10, %rdx
    # r10 currently has B base (loaded from stack). Keep B base in r10.
    # Actually r10 = B from stack: 56(%rsp) loaded before.
    # Compute B row address in a scratch register.
    movq %r10, %r11
    movq r_nj, %rsi
    imulq %rbp, %rsi
    leaq (%r11,%rsi,8), %r11   # r11 = B row k (but r11 is C later; fine in phase 1)

    # j loop over tmp row
    xorq %rdx, %rdx          # j=0
.L1_j:
    cmpq r_nj, %rdx
    jge .L1_j_done

    # vector part (4 elements)
    cmpq r_nj, %rdx
    jge .L1_j_scalar
    vmovupd (%r11,%rdx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%rax,%rdx,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%rax,%rdx,8)
    addq $4, %rdx
    jmp .L1_j
.L1_j_scalar:
    cmpq r_nj, %rdx
    jge .L1_j_done
    movsd (%r11,%rdx,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%rax,%rdx,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rax,%rdx,8)
    incq %rdx
    jmp .L1_j_scalar
.L1_j_done:

    incq %rbp
    jmp .L1_k

.L1_next_i:
    incq %rbx
    jmp .L1_i
.L1_done:

    # Phase 2
    xorq %rbx, %rbx          # i=0
.L2_i:
    cmpq r_ni, %rbx
    jge .L2_done

    # tmp row: rax = tmp + i*nj*8
    movq %r8, %rax
    movq r_nj, %rcx
    imulq %rbx, %rcx
    leaq (%rax,%rcx,8), %rax

    # D row: load D from stack
    movq 72(%rsp), %rcx      # D base
    movq r_nl, %rdx
    imulq %rbx, %rdx
    leaq (%rcx,%rdx,8), %rcx # D row i (use rcx as D row pointer)

    # Scale D row by beta
    vbroadcastsd %xmm1, %ymm3
    xorq %rdx, %rdx          # l=0
.L2_scale:
    cmpq r_nl, %rdx
    jge .L2_scale_done
    cmpq r_nl, %rdx
    jge .L2_scale_scalar
    vmovupd (%rcx,%rdx,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rdx,8)
    addq $4, %rdx
    jmp .L2_scale
.L2_scale_scalar:
    cmpq r_nl, %rdx
    jge .L2_scale_done
    vmovsd (%rcx,%rdx,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rdx,8)
    incq %rdx
    jmp .L2_scale_scalar
.L2_scale_done:

    # j loop over tmp row
    xorq %rbp, %rbp          # j=0
.L2_j:
    cmpq r_nj, %rbp
    jge .L2_next_i

    # s = tmp[i][j]
    movsd (%rax,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row: r11_point = C + j*nl*8 (C is at 64(%rsp), but r11 was modified in phase1)
    # We need C base. Load from stack each time.
    movq 64(%rsp), %r10      # C base
    movq r_nl, %rsi
    imulq %rbp, %rsi
    leaq (%r10,%rsi,8), %r10 # r10 = C row j

    # l loop
    xorq %rdx, %rdx          # l=0
.L2_l:
    cmpq r_nl, %rdx
    jge .L2_l_done

    # vector
    cmpq r_nl, %rdx
    jge .L2_l_scalar
    vmovupd (%r10,%rdx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%rcx,%rdx,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%rcx,%rdx,8)
    addq $4, %rdx
    jmp .L2_l
.L2_l_scalar:
    cmpq r_nl, %rdx
    jge .L2_l_done
    movsd (%r10,%rdx,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%rcx,%rdx,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rdx,8)
    incq %rdx
    jmp .L2_l_scalar
.L2_l_done:

    incq %rbp
    jmp .L2_j

.L2_next_i:
    incq %rbx
    jmp .L2_i
.L2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size mm2, .-mm2
