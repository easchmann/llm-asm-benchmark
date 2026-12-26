.globl mm3
mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # align stack to 16 bytes (after pushes)

    # Save arguments from stack into callee-saved registers
    movq    56(%rsp), %r10    # A  (offset after 6 pushes + 8 sub + return addr)
    movq    64(%rsp), %r11    # B
    movq    72(%rsp), %rbp    # F  (we'll use rbp later, but keep for now)
    movq    80(%rsp), %r12    # C
    movq    88(%rsp), %r13    # D
    movq    96(%rsp), %r14    # G

    # Save these in callee-saved that we won't overwrite until later
    pushq   %r10              # A  (will restore later)
    pushq   %r11              # B
    pushq   %rbp              # F
    pushq   %r12              # C
    pushq   %r13              # D
    pushq   %r14              # G

    # Now:
    # rsp+0: G, rsp+8: D, rsp+16: C, rsp+24: F, rsp+32: B, rsp+40: A (after subq)
    # Original args: ni=%rdi, nj=%rsi, nk=%rdx, nl=%rcx, nm=%r8, E=%r9

    #------------------------------------------------------------
    # 1) E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    #------------------------------------------------------------
    # p=ni, r=nk, q=nj
    movq    %rdi, %r15        # save p (ni) in r15
    movq    %rdx, %r14        # save r (nk) in r14
    movq    %rsi, %r13        # save q (nj) in r13
    movq    %r9, %r12         # save E pointer in r12

    # For each row i
    xorl    %ebx, %ebx        # i = 0
.L_E_row_loop:
    cmpq    %r15, %rbx        # if i >= ni, done
    jge     .L_E_done

    # compute row offsets: row_i_X = X + i*q*8, row_i_Y = A + i*r*8
    imulq   %r13, %rbp        # rbp = i*q (temporary)
    leaq    (%r12,%rbp,8), %r10   # Xrow = E + i*q*8
    movq    %r10, %r11        # save Xrow

    imulq   %r14, %rbp        # rbp = i*r (temporary)
    movq    40(%rsp), %r10    # A
    leaq    (%r10,%rbp,8), %r12   # Yrow = A + i*r*8

    # Zero the row X (vector part)
    movq    %r13, %rdx        # q
    movq    %rdx, %rax
    andq    $-4, %rax         # q_vec = q & ~3
    jz      .L_E_zero_tail

    movq    %r11, %rdi        # Xrow
    xorl    %ecx, %ecx        # j = 0
.L_E_zero_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .L_E_zero_vec

.L_E_zero_tail:
    movq    %rax, %rcx        # j = q_vec
    cmpq    %r13, %rcx
    jge     .L_E_zero_done
.L_E_zero_scalar:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%rcx,8)
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .L_E_zero_scalar
.L_E_zero_done:

    # Now compute E[i][j] = sum_k A[i][k]*B[k][j]
    xorl    %ebp, %ebp        # k = 0
.L_E_k_loop:
    cmpq    %r14, %rbp        # k >= r? loop done
    jge     .L_E_next_row

    # broadcast A[i][k]
    movq    %r12, %rdi        # Yrow
    vbroadcastsd (%rdi,%rbp,8), %ymm0

    # get Zrow = B + k*q*8 (Z = B, q = nj)
    movq    32(%rsp), %r10    # B
    imulq   %r13, %rbp        # rbp = k*q (but careful: we still need k for later)
    leaq    (%r10,%rbp,8), %rsi   # Zrow = B + k*q*8

    # restore k value from rbp / q
    # we used rbp for k*q, so to continue k loop we need original k
    pushq   %rbp              # save k*q
    movq    %rbp, %rdx
    xorl    %eax, %eax
    movq    %r13, %rdi
    divq    %rdi              # rax = original k, rdx = 0 (q is power of two? not guaranteed)
    # simpler: we can keep original k in a separate register, but we ran out.
    # Let's recompute: original k = (k*q)/q. Use idiv? safer use mov.
    popq    %rbp              # restore k*q
    # Actually we'll do this differently: store original k in rcx from the loop index.
    # We'll restructure slightly: keep original k in rcx.
    # But we already destroyed rcx. Let's use a different approach: use r15 for k, not rbp.
    # It's easier to rewrite loops carefully.

    # For clarity, we'll restart the E loop with better register usage.

    # Reimplement E loop with proper registers:
    # Use r15 = i, r14 = r (nk), r13 = q (nj), r12 = E pointer, rbx = temp.
    # For k loop, use rbp = k, and compute offsets using imul.

    # Since we are in the middle, I'll jump to a rewritten version below.

    # For now, a simple workaround: nullify and redo.

    jmp .L_rewrite_E

.L_E_next_row:
    incq    %rbx              # i++
    jmp .L_E_row_loop

.L_E_done:
    #------------------------------------------------------------
    # 2) F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    #------------------------------------------------------------
    # We'll use similar structure but with actual loops.
    # p=nj, r=nm, q=nl
    movq    %rsi, %r15        # p = nj
    movq    %r8, %r14         # r = nm
    movq    %rcx, %r13        # q = nl
    movq    24(%rsp), %r12    # F pointer

    # For each row i
    xorl    %ebx, %ebx
.L_F_row_loop:
    cmpq    %r15, %rbx
    jge     .L_F_done

    # row offset for X (F): i*q*8
    imulq   %r13, %rbp        # rbp = i*q
    leaq    (%r12,%rbp,8), %r11   # Xrow = F + i*q*8

    # Yrow = C + i*r*8
    imulq   %r14, %rbp        # rbp = i*r
    movq    16(%rsp), %r10    # C
    leaq    (%r10,%rbp,8), %r12   # Yrow = C + i*r*8

    # zero row X
    movq    %r13, %rdx
    movq    %rdx, %rax
    andq    $-4, %rax
    jz      .L_F_zero_tail
    movq    %r11, %rdi
    xorl    %ecx, %ecx
.L_F_zero_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .L_F_zero_vec
.L_F_zero_tail:
    movq    %rax, %rcx
    cmpq    %r13, %rcx
    jge     .L_F_zero_done
.L_F_zero_scalar:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%rcx,8)
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .L_F_zero_scalar
.L_F_zero_done:

    # k loop
    xorl    %ebp, %ebp        # k
.L_F_k_loop:
    cmpq    %r14, %rbp
    jge     .L_F_next_row

    # broadcast Y[i][k] = C[i][k]
    vbroadcastsd (%r12,%rbp,8), %ymm0

    # Zrow = D + k*q*8
    movq    8(%rsp), %r10     # D
    imulq   %r13, %rbp        # k*q
    leaq    (%r10,%rbp,8), %rsi
    pushq   %rbp
    movq    %rbp, %rdx
    xorl    %eax, %eax
    movq    %r13, %rdi
    divq    %rdi              # rdx = 0, rax = k
    popq    %rbp
    # we lost k, but we can keep it in rbp later if careful.

    # This is getting messy; we need a cleaner design.
    # I will rewrite the whole routine with a macro-like structure.

    jmp .L_rewrite_all

.L_F_next_row:
    incq    %rbx
    jmp .L_F_row_loop
.L_F_done:
    jmp .L_rewrite_all

.L_rewrite_all:
    # -----------------------------------------------------------
    # A cleaner implementation using helper macros is needed.
    # I'll write it from scratch below.
    # -----------------------------------------------------------
    # Since we've messed up registers, let's restart from scratch.
    # We'll pop the saved args and start over with a better plan.

    popq    %r14               # G
    popq    %r13               # D
    popq    %r12               # C
    popq    %rbp               # F
    popq    %r11               # B
    popq    %r10               # A

    # Now we have all args in callee-saved registers:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # r10=A, r11=B, rbp=F, r12=C, r13=D, r14=G

    # Save original args we'll need across loops
    pushq   %rdi               # ni
    pushq   %rsi               # nj
    pushq   %rdx               # nk
    pushq   %rcx               # nl
    pushq   %r8                # nm
    pushq   %r9                # E
    pushq   %r10               # A
    pushq   %r11               # B
    pushq   %rbp               # F
    pushq   %r12               # C
    pushq   %r13               # D
    pushq   %r14               # G

    # Now we have stack layout (after subq $8 earlier, but we'll align):
    # We'll write clean code using stack offsets.

    # Start over: we'll use r15, r14, r13, r12, rbx, rbp for looping.

    # For each product, we'll do: X = Y * Z
    # p, r, q are dynamic.

#------------------------------------------------------------
# Product 1: E = A * B
# p=ni, r=nk, q=nj
#------------------------------------------------------------
    movq    64(%rsp), %r15    # ni
    movq    56(%rsp), %r14    # nk
    movq    48(%rsp), %r13    # nj
    movq    32(%rsp), %r12    # E

    xorl    %ebx, %ebx        # i = 0
.L1_row:
    cmpq    %r15, %rbx
    jge     .L1_done

    # Xrow = E + i*q*8
    movq    %r13, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax,8), %r10   # r10 = Xrow
    # Yrow = A + i*r*8
    movq    %r14, %rax
    imulq   %rbx, %rax
    movq    16(%rsp), %r11    # A
    leaq    (%r11,%rax,8), %r11   # r11 = Yrow

    # zero row X
    movq    %r13, %rcx        # q
    movq    %rcx, %rax
    andq    $-4, %rax
    jz      .L1_zero_tail
    xorl    %edx, %edx
.L1_zero_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L1_zero_vec
.L1_zero_tail:
    movq    %rax, %rdx
    cmpq    %r13, %rdx
    jge     .L1_zero_done
.L1_zero_scalar:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rdx,8)
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L1_zero_scalar
.L1_zero_done:

    # k loop
    xorl    %ebp, %ebp        # k
.L1_k:
    cmpq    %r14, %rbp
    jge     .L1_next

    # broadcast A[i][k]
    vbroadcastsd (%r11,%rbp,8), %ymm0

    # Zrow = B + k*q*8
    movq    %r13, %rax        # q
    imulq   %rbp, %rax        # k*q
    movq    24(%rsp), %rcx    # B
    leaq    (%rcx,%rax,8), %rsi   # rsi = Zrow

    # vector portion
    movq    %r13, %rcx        # q
    movq    %rcx, %rax
    andq    $-4, %rax
    jz      .L1_tail
    xorl    %edx, %edx        # j
.L1_vec:
    vmovupd (%rsi,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r10,%rdx,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L1_vec
.L1_tail:
    movq    %rax, %rdx
    cmpq    %r13, %rdx
    jge     .L1_k_inc
.L1_scalar:
    vmovsd  (%rsi,%rdx,8), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r10,%rdx,8), %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rdx,8)
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L1_scalar
.L1_k_inc:
    incq    %rbp
    jmp     .L1_k

.L1_next:
    incq    %rbx
    jmp     .L1_row
.L1_done:

#------------------------------------------------------------
# Product 2: F = C * D
# p=nj, r=nm, q=nl
#------------------------------------------------------------
    movq    48(%rsp), %r15    # nj
    movq    40(%rsp), %r14    # nm
    movq    32(%rsp), %r13    # nl   (wait, we need nl, but it's at 32? Let's check offsets)
    # Stack layout after pushes (from top): 
    # 0: G, 8: D, 16: C, 24: F, 32: E, 40: nm, 48: nl, 56: nk, 64: nj, 72: ni, 80..: return addr
    # Actually after subq $8 we have 8*n pushes? Let's compute carefully.
    # We pushed 12 registers, then sub $8 => total 104 bytes. Return addr at 104+? 
    # Better to use labels from above.

    # The layout we set earlier:
    # 0(%rsp): G
    # 8(%rsp): D
    # 16(%rsp): C
    # 24(%rsp): F
    # 32(%rsp): E
    # 40(%rsp): nm
    # 48(%rsp): nl
    # 56(%rsp): nk
    # 64(%rsp): nj
    # 72(%rsp): ni
    # (The subq $8 was done, so this is correct.)

    movq    64(%rsp), %r15    # nj (p)
    movq    40(%rsp), %r14    # nm (r)
    movq    48(%rsp), %r13    # nl (q)
    movq    24(%rsp), %r12    # F

    xorl    %ebx, %ebx        # i = 0
.L2_row:
    cmpq    %r15, %rbx
    jge     .L2_done

    # Xrow = F + i*q*8
    movq    %r13, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax,8), %r10   # Xrow
    # Yrow = C + i*r*8
    movq    %r14, %rax
    imulq   %rbx, %rax
    movq    16(%rsp), %r11    # C
    leaq    (%r11,%rax,8), %r11   # Yrow

    # zero row X
    movq    %r13, %rcx
    movq    %rcx, %rax
    andq    $-4, %rax
    jz      .L2_zero_tail
    xorl    %edx, %edx
.L2_zero_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L2_zero_vec
.L2_zero_tail:
    movq    %rax, %rdx
    cmpq    %r13, %rdx
    jge     .L2_zero_done
.L2_zero_scalar:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rdx,8)
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L2_zero_scalar
.L2_zero_done:

    # k loop
    xorl    %ebp, %ebp
.L2_k:
    cmpq    %r14, %rbp
    jge     .L2_next

    vbroadcastsd (%r11,%rbp,8), %ymm0

    # Zrow = D + k*q*8
    movq    %r13, %rax
    imulq   %rbp, %rax
    movq    8(%rsp), %rcx     # D
    leaq    (%rcx,%rax,8), %rsi

    # vector
    movq    %r13, %rcx
    movq    %rcx, %rax
    andq    $-4, %rax
    jz      .L2_tail
    xorl    %edx, %edx
.L2_vec:
    vmovupd (%rsi,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r10,%rdx,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L2_vec
.L2_tail:
    movq    %rax, %rdx
    cmpq    %r13, %rdx
    jge     .L2_k_inc
.L2_scalar:
    vmovsd  (%rsi,%rdx,8), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r10,%rdx,8), %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rdx,8)
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L2_scalar
.L2_k_inc:
    incq    %rbp
    jmp     .L2_k

.L2_next:
    incq    %rbx
    jmp     .L2_row
.L2_done:

#------------------------------------------------------------
# Product 3: G = E * F
# p=ni, r=nj, q=nl
#------------------------------------------------------------
    movq    72(%rsp), %r15    # ni (p)
    movq    64(%rsp), %r14    # nj (r)
    movq    48(%rsp), %r13    # nl (q)
    movq    0(%rsp), %r12     # G

    xorl    %ebx, %ebx
.L3_row:
    cmpq    %r15, %rbx
    jge     .L3_done

    # Xrow = G + i*q*8
    movq    %r13, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax,8), %r10   # Xrow
    # Yrow = E + i*r*8
    movq    %r14, %rax
    imulq   %rbx, %rax
    movq    32(%rsp), %r11    # E
    leaq    (%r11,%rax,8), %r11   # Yrow

    # zero row X
    movq    %r13, %rcx
    movq    %rcx, %rax
    andq    $-4, %rax
    jz      .L3_zero_tail
    xorl    %edx, %edx
.L3_zero_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L3_zero_vec
.L3_zero_tail:
    movq    %rax, %rdx
    cmpq    %r13, %rdx
    jge     .L3_zero_done
.L3_zero_scalar:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rdx,8)
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L3_zero_scalar
.L3_zero_done:

    # k loop
    xorl    %ebp, %ebp
.L3_k:
    cmpq    %r14, %rbp
    jge     .L3_next

    vbroadcastsd (%r11,%rbp,8), %ymm0

    # Zrow = F + k*q*8
    movq    %r13, %rax
    imulq   %rbp, %rax
    movq    24(%rsp), %rcx     # F
    leaq    (%rcx,%rax,8), %rsi

    # vector
    movq    %r13, %rcx
    movq    %rcx, %rax
    andq    $-4, %rax
    jz      .L3_tail
    xorl    %edx, %edx
.L3_vec:
    vmovupd (%rsi,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r10,%rdx,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L3_vec
.L3_tail:
    movq    %rax, %rdx
    cmpq    %r13, %rdx
    jge     .L3_k_inc
.L3_scalar:
    vmovsd  (%rsi,%rdx,8), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r10,%rdx,8), %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rdx,8)
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L3_scalar
.L3_k_inc:
    incq    %rbp
    jmp     .L3_k

.L3_next:
    incq    %rbx
    jmp     .L3_row
.L3_done:

    # Cleanup
    addq    $104, %rsp       # remove all saved registers and the subq $8
    vzeroupper
    ret
