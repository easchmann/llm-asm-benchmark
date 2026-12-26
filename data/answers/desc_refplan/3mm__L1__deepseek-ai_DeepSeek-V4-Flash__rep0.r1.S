    .text
    .globl mm3
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Save sizes
    movq %rdi, %rbx      # ni
    movq %rsi, %rbp      # nj
    movq %rdx, %r12      # nk
    movq %rcx, %r13      # nl
    movq %r8,  %r14      # nm

    # Load pointers
    movq 56(%rsp), %r15  # A
    movq 64(%rsp), %rax  # B
    movq 72(%rsp), %rdx  # F (scratch)
    movq 80(%rsp), %rcx  # C
    movq 88(%rsp), %r8   # D
    movq 96(%rsp), %r9   # G

    # Save pointers on stack (to free regs)
    movq %r15, 0(%rsp)   # save A
    movq %rax, 8(%rsp)   # B
    movq %rcx, 16(%rsp)  # C
    movq %r8,  24(%rsp)  # D
    movq %rdx, 32(%rsp)  # F
    movq %r9,  40(%rsp)  # G

    # E pointer is still in r9? Actually r9 was original E, but we saved G in 40.
    # We must recover E (first pointer argument) – it was passed in r9, but we overwrote r9 above.
    # So we need to recover it from original stack: at entry, E was 9th arg = 8(%rsp) before our pushes.
    # On entry: rsp+8 = A, rsp+16 = B, rsp+24 = F, rsp+32 = C, rsp+40 = D, rsp+48 = G.
    # After prologue we have rsp+56 = A,64=B,72=F,80=C,88=D,96=G. E is not on stack; it's in r9 on entry.
    # We have not saved E. So we must save E earlier! But we didn't. Fix: we'll just use r9 as E (it was original E).
    # However we already used r9 for G. So now r9 = G, not E. We need to recover E from original registers.
    # Since we didn't save E, we can recompute it? No. We must adjust prologue to save E.
    # Instead, we will do: immediately after prologue, save E in a callee-saved reg (e.g. r15) before clobbering.
    # But we already used r15 for A. Let's restructure: we'll keep E in r15 from the start.

    # Correct approach: at entry, r9 = E. We'll save it in r15 right away.
    # But r15 is used later. We'll store it in a stack slot. Let's use 48(%rsp) for E.
    # Actually we have 8 spare bytes after subq $8 (since we only need 6 saves).
    # The stack slot 48(%rsp) is free (we only use 0..40). So:
    movq %r9, 48(%rsp)   # save E

    # Now load pointers from stack again:
    movq 56(%rsp), %r15  # A
    movq 64(%rsp), %rax  # B
    movq 72(%rsp), %rdx  # F
    movq 80(%rsp), %rcx  # C
    movq 88(%rsp), %r8   # D
    movq 96(%rsp), %r9   # G

    # Save A,B,C,D,F,G properly:
    movq %r15, 0(%rsp)
    movq %rax, 8(%rsp)
    movq %rcx, 16(%rsp)
    movq %r8,  24(%rsp)
    movq %rdx, 32(%rsp)
    movq %r9,  40(%rsp)
    # E is at 48(%rsp)

    # ---------- First product: E = A*B ----------
    # p=ni (rbx), r=nk (r12), q=nj (rbp)
    # X=E (48(%rsp)), Y=A (0(%rsp)), Z=B (8(%rsp))
    movq 48(%rsp), %r9   # E
    movq 0(%rsp), %r15   # A
    movq 8(%rsp), %r14   # B

    xorl %r13d, %r13d    # i = 0  (use r13 as row index, but we already have nl in r13? we saved nl in r13 earlier)
    # Oops, we used r13 for nl. We need a free register. Use r11 as row index? r11 is caller-saved, fine.
    # But we need to preserve r11? Not needed. Use r11 for row index.

    xorl %r11d, %r11d    # i=0
L1_i:
    cmpq %rbx, %r11      # i < ni
    jge L1_done
    # Compute row pointers
    movq %r11, %rax
    imulq %rbp, %rax     # i*nj
    leaq (%r9,%rax,8), %r10  # E+i*nj
    movq %r11, %rax
    imulq %r12, %rax     # i*nk
    leaq (%r15,%rax,8), %r13  # A+i*nk
    movq %r14, %r12      # Z = B (but we need B start, r12 is nk! we clobbered nk! Must not clobber sizes.)
    # We must not clobber r12 (nk) or r13 (nl) or others.
    # Let's use different registers for loop variables. Use rdi,rsi,rdx,rcx for scratch.
    # We'll use rdi = row index, rsi = column, etc. But we already used rdi etc. Since we saved sizes in rbx,rbp,r12,r13,r14, we can use rdi,rsi,rdx,rcx,r8,r9,r10,r11 as scratch.

    # We'll redo properly. For first product:
    # i in rdi, j in rsi, k in rdx, rowX in r10, rowY in r11, rowZ in rcx, q in rbp, r in r8? But r8 is free? r8 is saved nm? No, r8 used for nm but we saved it in r14. So r8 is free.
    # Let's use:
    # i = rdi (loop)
    # j = rsi
    # k = rdx
    # X row = r10
    # Y row = r11
    # Z row = r8
    # Z base = r9? but r9 holds E. We'll keep E base in a stack slot and reload when needed.

    # Actually we must be careful. Let's implement the triple loop for first product.

    movq 48(%rsp), %r10  # E base
    movq 0(%rsp), %r11   # A base
    movq 8(%rsp), %r8    # B base

    xorl %edi, %edi      # i = 0
L1_outer:
    cmpq %rbx, %rdi
    jge L1_done
    # zero row X (E row)
    movq %rdi, %rax
    imulq %rbp, %rax
    leaq (%r10,%rax,8), %rsi   # Xrow = E + i*nj
    xorl %ecx, %ecx            # j = 0
L1_zero:
    cmpq %rbp, %rcx
    jge L1_zero_done
    movq $0, (%rsi,%rcx,8)
    incq %rcx
    jmp L1_zero
L1_zero_done:
    # k loop
    xorl %edx, %edx            # k = 0
L1_k:
    cmpq %r12, %rdx            # k < nk
    jge L1_k_done
    # broadcast A[i][k]
    movq %rdi, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    vbroadcastsd (%r11,%rax,8), %ymm0
    # vector part j = 0..q-4 step 4
    xorl %ecx, %ecx            # j = 0
    movq %rbp, %r9
    andq $-4, %r9              # q4 = q & -4
L1_j_vec:
    cmpq %r9, %rcx
    jge L1_j_vec_done
    movq %rdx, %rax
    imulq %rbp, %rax
    addq %rcx, %rax
    vmovupd (%r8,%rax,8), %ymm1   # B[k][j..j+3]
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp L1_j_vec
L1_j_vec_done:
    # scalar tail
L1_j_scalar:
    cmpq %rbp, %rcx
    jge L1_j_scalar_done
    movq %rdx, %rax
    imulq %rbp, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi,%rcx,8), %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp L1_j_scalar
L1_j_scalar_done:
    incq %rdx
    jmp L1_k
L1_k_done:
    incq %rdi
    jmp L1_outer
L1_done:

    # ---------- Second product: F = C*D ----------
    # p=nj (rbp), r=nm (r14), q=nl (r13)
    # X=F (32(%rsp)), Y=C (16(%rsp)), Z=D (24(%rsp))
    movq 32(%rsp), %r10  # F base
    movq 16(%rsp), %r11  # C base
    movq 24(%rsp), %r8   # D base

    xorl %edi, %edi      # i = 0
L2_outer:
    cmpq %rbp, %rdi
    jge L2_done
    movq %rdi, %rax
    imulq %r13, %rax
    leaq (%r10,%rax,8), %rsi   # Xrow = F + i*nl
    xorl %ecx, %ecx
L2_zero:
    cmpq %r13, %rcx
    jge L2_zero_done
    movq $0, (%rsi,%rcx,8)
    incq %rcx
    jmp L2_zero
L2_zero_done:
    xorl %edx, %edx
L2_k:
    cmpq %r14, %rdx
    jge L2_k_done
    movq %rdi, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    vbroadcastsd (%r11,%rax,8), %ymm0
    xorl %ecx, %ecx
    movq %r13, %r9
    andq $-4, %r9
L2_j_vec:
    cmpq %r9, %rcx
    jge L2_j_vec_done
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp L2_j_vec
L2_j_vec_done:
L2_j_scalar:
    cmpq %r13, %rcx
    jge L2_j_scalar_done
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi,%rcx,8), %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp L2_j_scalar
L2_j_scalar_done:
    incq %rdx
    jmp L2_k
L2_k_done:
    incq %rdi
    jmp L2_outer
L2_done:

    # ---------- Third product: G = E*F ----------
    # p=ni (rbx), r=nj (rbp), q=nl (r13)
    # X=G (40(%rsp)), Y=E (48(%rsp)), Z=F (32(%rsp))
    movq 40(%rsp), %r10  # G base
    movq 48(%rsp), %r11  # E base
    movq 32(%rsp), %r8   # F base

    xorl %edi, %edi      # i = 0
L3_outer:
    cmpq %rbx, %rdi
    jge L3_done
    movq %rdi, %rax
    imulq %r13, %rax
    leaq (%r10,%rax,8), %rsi   # Xrow = G + i*nl
    xorl %ecx, %ecx
L3_zero:
    cmpq %r13, %rcx
    jge L3_zero_done
    movq $0, (%rsi,%rcx,8)
    incq %rcx
    jmp L3_zero
L3_zero_done:
    xorl %edx, %edx
L3_k:
    cmpq %rbp, %rdx
    jge L3_k_done
    movq %rdi, %rax
    imulq %rbp, %rax
    addq %rdx, %rax
    vbroadcastsd (%r11,%rax,8), %ymm0
    xorl %ecx, %ecx
    movq %r13, %r9
    andq $-4, %r9
L3_j_vec:
    cmpq %r9, %rcx
    jge L3_j_vec_done
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp L3_j_vec
L3_j_vec_done:
L3_j_scalar:
    cmpq %r13, %rcx
    jge L3_j_scalar_done
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi,%rcx,8), %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp L3_j_scalar
L3_j_scalar_done:
    incq %rdx
    jmp L3_k
L3_k_done:
    incq %rdi
    jmp L3_outer
L3_done:

    # Restore stack and return
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
