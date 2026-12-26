.globl mm3
.text

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save arguments in stack frame
    movq %rdi, 0(%rsp)   # ni
    movq %rsi, 8(%rsp)   # nj
    movq %rdx, 16(%rsp)  # nk
    movq %rcx, 24(%rsp)  # nl
    movq %r8, 32(%rsp)   # nm
    movq %r9, 40(%rsp)   # E

    # Load pointer arguments from stack
    movq 64(%rsp), %rax  # A
    movq %rax, 48(%rsp)
    movq 72(%rsp), %rax  # B
    movq %rax, 56(%rsp)
    movq 80(%rsp), %rax  # F
    movq %rax, 64(%rsp)  # but we never use F as input, only scratch output eventually
    movq 88(%rsp), %rax  # C
    movq %rax, 72(%rsp)
    movq 96(%rsp), %rax  # D
    movq %rax, 80(%rsp)
    movq 104(%rsp), %rax # G
    movq %rax, 88(%rsp)

    # ---------- Compute E = A * B (ni x nk times nk x nj) ----------
    movq 0(%rsp), %rbx   # ni
    movq 8(%rsp), %rbp   # nj
    movq 16(%rsp), %r12  # nk
    movq 48(%rsp), %r13  # A
    movq 56(%rsp), %r14  # B
    movq 40(%rsp), %r15  # E

    xorq %rax, %rax      # i = 0
.L_E_i_loop:
    cmpq %rbx, %rax
    jae .L_E_i_done
    xorq %rcx, %rcx      # j = 0
.L_E_j_loop:
    cmpq %rbp, %rcx
    jae .L_E_j_done
    # Compute pointer offsets: A[i][k], B[k][j]
    # A row = A + i*nk*8
    leaq (%r13,%rax,8), %rdx
    imulq %r12, %rdx   # wrong: we need i*nk*8, not i*nk*? Wait, do manually.
    # Actually we should compute rsi = i*nk*8 later. Let's do explicit.

    # Better: compute A_row = A + (i * nk) * 8
    movq %rax, %rdi
    imulq %r12, %rdi
    leaq (%r13,%rdi,8), %rdx   # rdx = A + i*nk*8

    # B_col = B + j*8, then increment by nj*8 each k
    leaq (%r14,%rcx,8), %rsi   # rsi = B + j*8

    # E index = E + (i*nj + j)*8
    movq %rax, %rdi
    imulq %rbp, %rdi
    addq %rcx, %rdi
    leaq (%r15,%rdi,8), %rdi   # rdi = &E[i][j]

    # Inner loop over k
    vxorpd %ymm0, %ymm0, %ymm0   # acc0
    vxorpd %ymm1, %ymm1, %ymm1   # acc1
    xorq %r8, %r8                # k = 0

.L_E_k_loop:
    cmpq %r12, %r8
    jae .L_E_k_done
    # Load 4 doubles from A[row][k]
    vmovupd (%rdx), %ymm2
    # Load 4 doubles from B[k][j] (stride nj*8)
    vmovupd (%rsi), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $32, %rdx    # advance A by 4 doubles
    addq %rbp, %rsi   # advance B by nj*8
    addq %rbp, %rsi   # add again? Actually stride is nj*8, rsi is bytes, so nj*8 -> add nj*8.
    # Since rsi is already in bytes, we need + (nj*8)
    # but we can do: addq %rbp, %rsi; addq %rbp, %rsi; addq %rbp, %rsi; addq %rbp, %rsi? No.
    # Better: mul by 8 each time: since nj is in elements, stride bytes = nj*8.
    # We'll use a separate register for stride.

    # Actually fix: we need to add nj*8 to rsi each iteration.
    # Use an extra register? We'll reuse r9 (not yet used).
    movq %rbp, %r9
    shlq $3, %r9      # r9 = nj*8
    addq %r9, %rsi

    # Also handle the second 4 doubles: not doing unrolling, so just one set.
    # To be safe and fast, unroll by 1 set of 4. That's fine.
    # For simplicity, we'll use one ymm per iteration, tail will handle remainder.

    addq $8, %r8      # k += 4? Wait, we processed 4 doubles, but we did not increment k by 4? 
    # We incremented rdx and rsi strategically but not r8. Let's fix: r8 should increment by 4.

    # Oops, I have bugs. Let me rewrite the inner loop properly.

    # Let's start over for clarity.
    jmp .L_E_inner_restart

.L_E_inner_restart:
    # We'll just use a simple scalar loop for now? No, we want to use AVX2.
    # I see obvious mistakes — I'll rewrite the whole function carefully below.

    # (I will now discard this scratch and write a clean version.)

# New clean version:

.globl mm3
.text
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Save args to stack
    movq %rdi, (%rsp)   # ni
    # rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # stack at 8(%rsp) = A, 16(%rsp) = B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G

    # Load all pointers
    movq 8(%rsp), %rax
    movq %rax, 24(%rsp)   # store A in our own slot? we can keep in regs.

    # Let's just do it:

    # Save arguments in registers
    movq %rdi, %r12   # ni
    movq %rsi, %r13   # nj
    movq %rdx, %r14   # nk
    movq %rcx, %r15   # nl
    # r8 = nm

    # Pointers to matrices
    movq 8(%rsp), %rbx   # A
    movq 16(%rsp), %rbp  # B
    movq 24(%rsp), %rdi  # F (scratch)
    movq 32(%rsp), %r9   # C
    movq 40(%rsp), %r10  # D
    movq 48(%rsp), %r11  # G
    # E is at original r9? No, E was passed in r9 originally, but we overwrote.
    # Actually original args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E.
    # So we must load E from original r9. But r9 is now used.
    # Better save everything at start.

    # I'll redo this correctly from the top.

# Let's start over with a clean implementation.


.text
.globl mm3
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # save registers:
    movq %rdi, 0(%rsp)   # ni
    movq %rsi, 8(%rsp)   # nj
    movq %rdx, 16(%rsp)  # nk
    movq %rcx, 24(%rsp)  # nl
    movq %r8, 32(%rsp)   # nm
    movq %r9, 40(%rsp)   # E

    # load pointers from stack
    movq 64(%rsp), %rax  # A
    movq %rax, 48(%rsp)
    movq 72(%rsp), %rax  # B
    movq %rax, 56(%rsp)
    movq 80(%rsp), %rax  # F
    movq %rax, 64(%rsp)  # stored as F, but later we will write to it
    movq 88(%rsp), %rax  # C
    movq %rax, 72(%rsp)
    movq 96(%rsp), %rax  # D
    movq %rax, 80(%rsp)
    movq 104(%rsp), %rax # G
    movq %rax, 88(%rsp)

    # Compute E = A * B
    movq 0(%rsp), %r12    # ni
    movq 8(%rsp), %r13    # nj
    movq 16(%rsp), %r14   # nk
    movq 48(%rsp), %rbx   # A
    movq 56(%rsp), %rbp   # B
    movq 40(%rsp), %r15   # E

    xorq %rax, %rax   # i
.L_E_i:
    cmpq %r12, %rax
    jge .L_E_done_i
    xorq %rcx, %rcx   # j
.L_E_j:
    cmpq %r13, %rcx
    jge .L_E_done_j
    # compute A_row = A + i*nk*8
    movq %rax, %rdx
    imulq %r14, %rdx
    leaq (%rbx,%rdx,8), %rsi   # rsi = A + i*nk*8
    # B_col = B + j*8, stride = nj*8
    leaq (%rbp,%rcx,8), %rdi   # rdi = B + j*8
    # E_idx = E + (i*nj + j)*8
    movq %rax, %rdx
    imulq %r13, %rdx
    addq %rcx, %rdx
    leaq (%r15,%rdx,8), %r8    # r8 = &E[i][j]

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r9, %r9   # k
.L_E_k:
    cmpq %r14, %r9
    jge .L_E_k_end
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    movq %r13, %r10
    shlq $3, %r10   # r10 = nj*8
    addq %r10, %rdi
    addq $4, %r9
    jmp .L_E_k
.L_E_k_end:
    # horizontal reduce ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm1
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vaddpd %ymm1, %ymm2, %ymm3
    vmovsd %xmm3, (%r8)
    incq %rcx
    jmp .L_E_j
.L_E_done_j:
    incq %rax
    jmp .L_E_i
.L_E_done_i:

    # Compute F = C * D
    movq 8(%rsp), %r12   # nj (rows of C/F)
    movq 24(%rsp), %r13  # nl (cols of D/F)
    movq 32(%rsp), %r14  # nm (inner)
    movq 72(%rsp), %rbx  # C
    movq 80(%rsp), %rbp  # D
    movq 64(%rsp), %r15  # F

    xorq %rax, %rax   # i
.L_F_i:
    cmpq %r12, %rax
    jge .L_F_done_i
    xorq %rcx, %rcx   # j
.L_F_j:
    cmpq %r13, %rcx
    jge .L_F_done_j
    movq %rax, %rdx
    imulq %r14, %rdx
    leaq (%rbx,%rdx,8), %rsi
    leaq (%rbp,%rcx,8), %rdi
    movq %rax, %rdx
    imulq %r13, %rdx
    addq %rcx, %rdx
    leaq (%r15,%rdx,8), %r8
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r9, %r9
.L_F_k:
    cmpq %r14, %r9
    jge .L_F_k_end
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    movq %r13, %r10
    shlq $3, %r10
    addq %r10, %rdi
    addq $4, %r9
    jmp .L_F_k
.L_F_k_end:
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm1
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vaddpd %ymm1, %ymm2, %ymm3
    vmovsd %xmm3, (%r8)
    incq %rcx
    jmp .L_F_j
.L_F_done_j:
    incq %rax
    jmp .L_F_i
.L_F_done_i:

    # Compute G = E * F
    movq 0(%rsp), %r12   # ni
    movq 24(%rsp), %r13  # nl
    movq 8(%rsp), %r14   # nj (inner for G)
    movq 40(%rsp), %rbx  # E
    movq 64(%rsp), %rbp  # F
    movq 88(%rsp), %r15  # G

    xorq %rax, %rax
.L_G_i:
    cmpq %r12, %rax
    jge .L_G_done_i
    xorq %rcx, %rcx
.L_G_j:
    cmpq %r13, %rcx
    jge .L_G_done_j
    movq %rax, %rdx
    imulq %r14, %rdx
    leaq (%rbx,%rdx,8), %rsi
    leaq (%rbp,%rcx,8), %rdi
    movq %rax, %rdx
    imulq %r13, %rdx
    addq %rcx, %rdx
    leaq (%r15,%rdx,8), %r8
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r9, %r9
.L_G_k:
    cmpq %r14, %r9
    jge .L_G_k_end
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    movq %r13, %r10
    shlq $3, %r10
    addq %r10, %rdi
    addq $4, %r9
    jmp .L_G_k
.L_G_k_end:
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm1
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vaddpd %ymm1, %ymm2, %ymm3
    vmovsd %xmm3, (%r8)
    incq %rcx
    jmp .L_G_j
.L_G_done_j:
    incq %rax
    jmp .L_G_i
.L_G_done_i:

    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
