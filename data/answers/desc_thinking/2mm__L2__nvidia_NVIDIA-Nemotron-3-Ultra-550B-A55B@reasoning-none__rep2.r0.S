.global mm2
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    vzeroupper

    movq %rdi, %r12     # ni
    movq %rsi, %r13     # nj
    movq %rdx, %r14     # nk
    movq %rcx, %r15     # nl
    movq %r8, %r9       # A
    movq %r9, %r10      # B
    movq 16(%rbp), %r11 # C
    movq 24(%rbp), %rdi # D
    movq %r9, %rax      # tmp (r9 is tmp, but we need to save it)

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # r8 = alpha, r9 = beta
    # stack: tmp, A, B, C, D
    # Fix register assignment per System V AMD64 ABI:
    # rdi, rsi, rdx, rcx, r8, r9 are first 6 integer args.
    # So:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # r8 = alpha, r9 = beta
    # Stack: 16(%rbp)=tmp, 24(%rbp)=A, 32(%rbp)=B, 40(%rbp)=C, 48(%rbp)=D
    # Let's reload correctly.

    movq %rdi, %r12     # ni
    movq %rsi, %r13     # nj
    movq %rdx, %r14     # nk
    movq %rcx, %r15     # nl
    vmovsd %xmm0, %xmm10 # alpha
    vmovsd %xmm1, %xmm11 # beta
    movq 16(%rbp), %r8  # tmp
    movq 24(%rbp), %r9  # A
    movq 32(%rbp), %r10 # B
    movq 40(%rbp), %r11 # C
    movq 48(%rbp), %rdi # D

    # Now registers:
    # r12=ni, r13=nj, r14=nk, r15=nl
    # xmm10=alpha, xmm11=beta
    # r8=tmp, r9=A, r10=B, r11=C, rdi=D

    # Precompute strides
    movq %r13, %rax
    imulq $8, %rax, %rbx        # rbx = nj*8 (stride for tmp row, A row? A is ni x nk, so A stride = nk*8)
    movq %r14, %rax
    imulq $8, %rax, %rcx        # rcx = nk*8 (stride for A row)
    movq %r15, %rax
    imulq $8, %rax, %rdx        # rdx = nl*8 (stride for C row, D row)
    # B is nk x nj, B stride = nj*8 = rbx
    # C is nj x nl, C stride = nl*8 = rdx
    # D is ni x nl, D stride = nl*8 = rdx
    # tmp is ni x nj, tmp stride = nj*8 = rbx

    vmovsd %xmm10, %xmm12       # broadcast alpha? no, keep scalar for mulsd
    vmovsd %xmm11, %xmm13       # beta

    # Loop i = 0 .. ni-1
    xorq %rax, %rax             # i
.L_loop_i:
    cmpq %r12, %rax
    jge .L_end_i

    # For this i, compute tmp[i][:] = alpha * A[i][:] * B
    # tmp row i at r8 + i*rbx
    # A row i at r9 + i*rcx
    movq %r8, %rsi
    leaq (%rsi,%rax,8), %rsi    # rsi = tmp + i*8? No, tmp stride is rbx (nj*8). So tmp row i = r8 + i*rbx.
    # Actually r8 is base tmp. Row i offset = i * nj * 8 = i * rbx.
    leaq (%r8,%rax,8), %rsi     # Wrong: rax is i, but stride is rbx, not 8.
    imulq %rbx, %rax, %rsi      # rsi = i * rbx
    addq %r8, %rsi              # rsi = tmp + i*rbx

    movq %r9, %rdi              # A base
    imulq %rcx, %rax, %rdi      # rdi = i * rcx? rcx is nk*8. So A row i = r9 + i*rcx.
    addq %r9, %rdi              # rdi = A + i*rcx

    # Now compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # For each j in 0..nj-1:
    xorq %rbx, %rbx             # j
.L_loop_j:
    cmpq %r13, %rbx
    jge .L_end_j

    # tmp[i][j] at rsi + j*8
    # Compute dot product of A[i][:] (length nk) and B[:][j] (stride nj*8 = rbx_stride? Wait, B is nk x nj, row-major. B[k][j] at B + k*nj*8 + j*8. So stride between k is nj*8. Let's call B_stride = nj*8 = rbx (but rbx is used for j). Let's save B_stride in rbp.
    # We have rbx = j. Need another register for B_stride.
    # Available: rbp, maybe others.
    # Let's use rbp for B_stride = nj*8.
    # But we used rbx for nj*8 earlier. Now rbx is j. Conflict.
    # Let's rename: stride_nj8 = nj*8. We computed it in rbx earlier but then overwrote rbx with j.
    # Let's save stride_nj8 in rbp before loop j.
    # Actually, we can compute B_stride = nj*8 = r13*8. Keep in rbp.

    # Let's restructure: before loop i, compute strides in saved registers.
    # r12=ni, r13=nj, r14=nk, r15=nl
    # Strides:
    # A_stride = nk*8 (rcx)
    # B_stride = nj*8
    # C_stride = nl*8 (rdx)
    # D_stride = nl*8 (rdx)
    # tmp_stride = nj*8
    # So B_stride = tmp_stride = nj*8.
    # Let's put nj*8 in rbp.
    movq %r13, %rbp
    imulq $8, %rbp, %rbp        # rbp = nj*8 (B_stride, tmp_stride)

    # Now loop i:
    xorq %rax, %rax             # i
.L_loop_i:
    cmpq %r12, %rax
    jge .L_end_i

    # tmp_row = tmp + i * rbp
    leaq (%r8,%rax,8), %rsi     # Wait, i*rbp not i*8.
    imulq %rbp, %rax, %rsi
    addq %r8, %rsi              # rsi = tmp_row_i

    # A_row = A + i * rcx (rcx = nk*8)
    imulq %rcx, %rax, %rdi
    addq %r9, %rdi              # rdi = A_row_i

    # Loop j
    xorq %rbx, %rbx             # j
.L_loop_j:
    cmpq %r13, %rbx
    jge .L_end_j

    # Compute dot product for tmp[i][j]
    # Accumulator in xmm0
    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
    xorq %rcx, %rcx             # k
.L_loop_k:
    cmpq %r14, %rcx
    jge .L_end_k

    # A[i][k] at rdi + k*8
    vmovsd (%rdi,%rcx,8), %xmm1 # A_ik
    # B[k][j] at B + k*rbp + j*8 (since B_stride = rbp = nj*8)
    vmovsd (%r10,%rcx,8), %xmm2 # Wait, B base is r10. B[k][j] = r10 + k*rbp + j*8.
    leaq (%r10,%rcx,8), %r11    # r11 = B + k*8? No, k*rbp.
    imulq %rbp, %rcx, %r11      # r11 = k*rbp
    addq %r10, %r11             # r11 = B + k*rbp
    vmovsd (%r11,%rbx,8), %xmm2 # B_kj

    vmulsd %xmm1, %xmm2, %xmm1  # A_ik * B_kj
    vaddsd %xmm1, %xmm0, %xmm0  # sum +=
    incq %rcx
    jmp .L_loop_k
.L_end_k:
    # Multiply by alpha
    vmulsd %xmm10, %xmm0, %xmm0
    # Store to tmp[i][j] = rsi + j*8
    vmovsd %xmm0, (%rsi,%rbx,8)

    incq %rbx
    jmp .L_loop_j
.L_end_j:

    incq %rax
    jmp .L_loop_i
.L_end_i:

    # Now tmp = alpha * A * B (size ni x nj)
    # Compute D = tmp * C + beta * D
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # For each i, l: D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]

    # Strides:
    # tmp_stride = rbp (nj*8)
    # C_stride = rdx (nl*8)
    # D_stride = rdx (nl*8)

    xorq %rax, %rax             # i
.L_loop_i2:
    cmpq %r12, %rax
    jge .L_end_i2

    # tmp_row = tmp + i*rbp
    imulq %rbp, %rax, %rsi
    addq %r8, %rsi              # rsi = tmp_row_i

    # D_row = D + i*rdx
    imulq %rdx, %rax, %rdi
    addq %rdi, %rdi? No, rdi is D base. Let's use rdi for D_row.
    movq 48(%rbp), %rdi         # D base (saved at 48(%rbp)? Wait, we moved D to rdi earlier but overwrote.
    # We have D base in memory at 48(%rbp) relative to original rbp? No, we pushed rbp? No, we didn't push rbp. rbp is used for stride.
    # Stack frame: rbp points to base? We did "movq %rsp, %rbp" at start. So 48(%rbp) is D argument.
    # But we used rbp for stride. So we lost frame pointer.
    # Let's save D base in a register, say r15? r15=nl. r14=nk. r13=nj. r12=ni.
    # We have r11 free? r11 was used for C base. C base is at 40(%rbp). Let's save D base in r11.
    # Actually, before loop i2, load D_base and C_base.
    # C base is at 40(%rbp) (original rbp). But we overwrote rbp.
    # We need to save original rbp or load from stack using rsp.
    # Since we pushed registers, stack offset changed.
    # At function entry: push rbp (8), then push rbx,r12,r13,r14,r15 (5*8=40). Total 48 bytes pushed.
    # Original arguments on stack at 16,24,32,40,48 bytes from original rbp.
    # Original rbp = rsp at entry. After pushes, rsp = rbp - 48.
    # So arguments are at rsp + 48 + 16 = rsp+64? Let's calculate:
    # Entry: rsp -> ret addr. rbp = rsp.
    # push rbp: rsp-8, [rsp]=old rbp.
    # push rbx: rsp-16
    # push r12: rsp-24
    # push r13: rsp-32
    # push r14: rsp-40
    # push r15: rsp-48
    # Now rsp = rbp - 48.
    # Arguments were at rbp+16, rbp+24, rbp+32, rbp+40, rbp+48.
    # Now at rsp+48+16 = rsp+64, rsp+72, rsp+80, rsp+88, rsp+96.
    # This is messy. Better to save needed pointers in registers before overwriting rbp.
    # We have r11 free? Let's check usage.
    # Registers: rax,rbx,rcx,rdx,rsi,rdi,rbp,rsp,r8,r9,r10,r11,r12,r13,r14,r15.
    # Used: r12=ni, r13=nj, r14=nk, r15=nl.
    # r8=tmp, r9=A, r10=B, r11=C, rdi=D (but rdi overwritten).
    # rbp = stride_nj8.
    # rcx = stride_nk8 (A_stride).
    # rdx = stride_nl8 (C_stride, D_stride).
    # So we have r11 = C base. Good.
    # Need D base. No free register. Save D base on stack or in xmm? Use stack.
    # Let's push D base at start.
    # Or use rdi for D base and don't overwrite until needed.
    # In loop i2, we need D_row = D_base + i*rdx.
    # We can keep D_base in rdi throughout.
    # But in loop i we used rdi for A_row. We can restore.
    # Let's keep D_base in rdi always. In loop i, use another register for A_row (e.g., rdx? but rdx is stride).
    # Let's redo register allocation cleanly.

    # Restart register plan:
    # Callee-saved: rbx, rbp, r12, r13, r14, r15.
    # Use them for loop indices and strides.
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # rbx = stride_nj8 (nj*8)  (tmp_stride, B_stride)
    # rbp = stride_nk8 (nk*8)  (A_stride)
    # rsi = stride_nl8 (nl*8)  (C_stride, D_stride)  -- but rsi is callee-saved? No, rsi is caller-saved. Use rdi? rdi caller-saved.
    # Need callee-saved for strides to survive loops.
    # We have rbx, rbp, r12-r15. That's 6 registers.
    # Need ni, nj, nk, nl (4), stride_nj8, stride_nk8, stride_nl8 (3). Total 7. Not enough.
    # Can compute strides on fly or keep in caller-saved if loops nested carefully.
    # Or spill one to stack.

    # Let's use:
    # r12=ni, r13=nj, r14=nk, r15=nl
    # rbx = stride_nj8
    # rbp = stride_nk8
    # stack slot for stride_nl8 (8 bytes)
    # Pointers: tmp, A, B, C, D. 5 pointers. Caller-saved: r8,r9,r10,r11, rdi,rsi,rdx,rcx.
    # Use r8=tmp, r9=A, r10=B, r11=C, rdi=D. (5 registers, good).
    # alpha in xmm10, beta in xmm11.
    # Loop counters: rax (i), rcx (k), rdx (j), rsi (l). All caller-saved.

    # This works. Let's implement with this allocation.

    # Code start:
    # Save callee-saved: rbx, rbp, r12, r13, r14, r15.
    # Load args:
    # rdi=ni -> r12
    # rsi=nj -> r13
    # rdx=nk -> r14
    # rcx=nl -> r15
    # xmm0=alpha -> xmm10
    # xmm1=beta -> xmm11
    # Stack: tmp, A, B, C, D at 16,24,32,40,48(%rbp) after push rbp? No, standard prologue:
    # push rbp; mov rsp, rbp. Then args at 16(%rbp)...
    # But we push rbx,r12,r13,r14,r15 after. So relative to rbp, args at 16,24,32,40,48.
    # So we can load from (%rbp) offsets.

    # Let's write the full asm with this plan.
