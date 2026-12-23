    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Arguments:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # r8 = tmp
    # r9 = A
    # stack (8(%rsp) + 8 = 16(%rsp)) = B
    # stack = C
    # stack = D

    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack arguments
    movq 56(%rsp), %r10   # B (32(%rsp) after 6 pushes + return addr 8)
    movq 64(%rsp), %r11   # C
    movq 72(%rsp), %r12   # D

    # Save arguments to callee-saved regs / locals
    movq %rdi, %rbx       # ni
    movq %rsi, %rbp       # nj
    movq %rdx, %r13       # nk
    movq %rcx, %r14       # nl

    # Broadcast alpha, beta
    vbroadcastsd %xmm0, %ymm8   # ymm8 = alpha
    vbroadcastsd %xmm1, %ymm9   # ymm9 = beta

    # ---------- Phase 1: tmp = alpha * A * B ----------
    # Loop: for i in 0..ni-1
    #   for j in 0..nj-1
    #     tmp[i*nj+j] = alpha * sum_k A[i*nk+k] * B[k*nj+j]

    xorq %r15, %r15              # i = 0
phase1_i_loop:
    cmpq %rbx, %r15
    jge phase1_i_done

    # For each i, start with zero accumulator row (vector over j)
    # We'll compute tmp row i in chunks of 4

    xorq %rbx, %rbx              # Wait - we overwrote ni! Need to reload.
    # Actually let's restructure. Use stack to keep ni.
    # But rbx was pushed; we can reload ni from the saved %rdi elsewhere.
    # Simpler: reload ni from a stack local.

    jmp phase1_restructure
phase1_i_rest:
phase1_i_done:
    jmp phase2_restructure_dummy

# Let's just rewrite cleanly instead of patching. Resetting.

phase2_restructure_dummy:
phase1_restructure:
    nop

# ========== CLEAN IMPLEMENTATION ==========

# Re-execute from scratch with proper register usage.

# Reload D pointer correctly and start over in a clean block.
# (We will just fall through to the real code below.)

# Reset stack and registers to initial state is messy; better to write the
# full clean implementation in one shot. Let's do that.

# Skip the experimental block above
    jmp real_start
    .align 16

real_start:
    # At this point pushes have been done. Arguments are:
    # ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D
    # But we may have clobbered things. To be safe, re-read from stack.
    # Since we pushed 6 x 8 = 48 bytes, plus ret addr 8 = 56 offset.
    # Original stack args were at 8(%rsp) with ret addr at 0.
    # After 6 pushes, B = 8+48 = 56(%rsp), C = 64(%rsp), D = 72(%rsp).

    movq 56(%rsp), %r14    # B
    movq 64(%rsp), %r15    # C
    movq 72(%rsp), %r11    # D

    # Reload scalar args from registers that we saved / re-derive:
    # We pushed rbx,rbp,r12,r13,r14,r15 - so those regs are clobbered now
    # (just leftover values). But args were originally in rdi,rsi,rdx,rcx,
    # xmm0,xmm1, r8, r9. Those weren't pushed, so they're still intact.
    # Verify: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
    # r8=tmp, r9=A. And we haven't touched them since entry.

    # Let's confirm nothing else touched them. We used r10, r11 briefly
    # (r11 = D now). r12 was used (holds original D but clobbered by
    # earlier movq). Anyway, main args rdi..r9 are intact.

    # Save to callee-saved and stack
    pushq %rdi           # save ni
    pushq %rsi           # save nj
    pushq %rdx           # save nk
    pushq %rcx           # save nl
    pushq %r8            # save tmp
    pushq %r9            # save A

    movq %rsp, %rbp      # rbp = base of saved args
    # Offsets in this save block (16(%rbp) = ni? Let's map)
    # %rbp+0 = A
    # %rbp+8 = tmp
    # %rbp+16 = nl
    # %rbp+24 = nk
    # %rbp+32 = nj
    # %rbp+40 = ni

    vbroadcastsd %xmm0, %ymm8    # ymm8 = alpha
    vbroadcastsd %xmm1, %ymm7    # ymm7 = beta

# ================= Phase 1: tmp = alpha * A * B =================
# For i in 0..ni-1:
#   For j in 0..nj-1:
#     acc = 0
#     For k in 0..nk-1: acc += A[i*nk+k] * B[k*nj+j]
#     tmp[i*nj+j] = alpha * acc

    xorq %r12, %r12              # i = 0
p1_i:
    movq 40(%rbp), %rax          # ni
    cmpq %rax, %r12
    jge p1_i_done

    # Compute &A[i*nk] -> r13
    movq 24(%rbp), %rax          # nk
    movq %r12, %r13
    imulq %rax, %r13             # i*nk (in elements)
    movq 0(%rbp), %rdx           # A base
    leaq (%rdx, %r13, 8), %r13   # &A[i*nk]

    # Compute &tmp[i*nj] -> r14
    movq 32(%rbp), %rax          # nj
    movq %r12, %r14
    imulq %rax, %r14             # i*nj
    movq 8(%rbp), %rdx           # tmp base
    leaq (%rdx, %r14, 8), %r14   # &tmp[i*nj]

    xorq %r15, %r15              # j = 0
p1_j:
    movq 32(%rbp), %rax          # nj
    cmpq %rax, %r15
    jge p1_j_done

    # Vectorized innerk over k when nk >= 4 and nj allows...
    # But because B is accessed with stride nj, we can vectorize over j not k.
    # Choice: For each i, j-vector: accumulate over k.
    # For each k, load A[i,k] scalar, broadcast, load B[k, j..j+3] vector,
    # accumulate.
    # This amortizes the A load over 4 j's.

    # So, change structure: outer i, inner k, innermost j-vector.

    # Actually restructure: use j-vector loop as the innermost.

    # Reset: for this (i, j..j+3) block, we need k loop = nj too slow scalar.
    # Let's do it in the loop below.

    # See p1_vec_j for the vector path.

    # ---- Vectorized j path: j = 0, 4, 8, ... ----
    # We will handle all j in the loop; check if j+3 < nj.

    movq 32(%rbp), %rax          # nj
    movq %rax, %rdx
    subq %r15, %rdx              # remaining = nj - j
    cmpq $4, %rdx
    jl p1_scalar_j               # if remaining < 4, scalar path

    # Vector path: acc0-3 = 0
    vxorpd %ymm0, %ymm0, %ymm0   # acc vector (4 doubles)
    # Loop over k
    xorq %rdx, %rdx              # k = 0
p1_k:
    movq 24(%rbp), %rax          # nk
    cmpq %rax, %rdx
    jge p1_k_done

    # Aik = A[i*nk + k]
    movq %rdx, %rax              # k
    # r13 already points at &A[i*nk]; index by k*8
    vbroadcastsd (%r13, %rax, 8), %ymm3   # ymm3 = Aik

    # B[k*nj + j .. j+3]
    movq 32(%rbp), %rcx          # nj
    movq %rdx, %rsi
    imulq %rcx, %rsi             # k*nj
    addq %r15, %rsi              # + j
    movq 56(%rbp), %rdi          # B base (14 pushes back? need to fix)
    # Wait: we saved 6 args at rbp.. then before that 6 pushes.
    # Total pushes before rbp dp: 6 + ret 8 + 6 args x 8 = 56
    # Original stack args offset calculation:
    # At entry: return addr at 0(%rsp), arg7 (B) at 8(%rsp), C at 16, D at 24.
    # After 6 pushes (48 bytes): B at 56(%rsp), C at 64, D at 72. (this is
    # what we did earlier).
    # Then an extra 6 more pushes (48 bytes) for rdi..r9 args saved.
    # So now relative to current %rsp (== %rbp base):
    # ret addr at 96, B at 104, C at 112, D at 120.
    movq 104(%rbp), %rdi         # B base
    vmovupd (%rdi, %rsi, 8), %ymm2   # ymm2 = B[k, j..j+3]

    vfmadd231pd %ymm3, %ymm2, %ymm0   # acc += Aik * Bkrow

    incq %rdx
    jmp p1_k
p1_k_done:

    # tmp[i,j..j+3] = alpha * acc
    vmulpd %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%r14, %r15, 8)

    addq $4, %r15
    jmp p1_j

p1_scalar_j:
    # Scalar inner product for j..nj-1
    xorpd %xmm0, %xmm0           # acc = 0
    xorq %rdx, %rdx              # k = 0
p1_sk:
    movq 24(%rbp), %rax
    cmpq %rax, %rdx
    jge p1_sk_done

    movq %rdx, %rax
    movsd (%r13, %rax, 8), %xmm1    # Aik

    movq 32(%rbp), %rcx
    movq %rdx, %rsi
    imulq %rcx, %rsi
    addq %r15, %rsi
    movq 104(%rbp), %rdi
    movsd (%rdi, %rsi, 8), %xmm2    # Bkj

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp p1_sk
p1_sk_done:
    mulsd %xmm8, %xmm0
    movsd %xmm0, (%r14, %r15, 8)
    incq %r15
    jmp p1_j

p1_j_done:
    incq %r12
    jmp p1_i

p1_i_done:

# ================= Phase 2: D = tmp * C * beta_or_1 =================
# Actually D = (alpha*A*B) * C + beta * D.
# Let's compute: For i in 0..ni-1, for l in 0..nl-1:
#   acc = sum_j tmp[i*nj+j] * C[j*nl+l]
#   D[i*nl+l] = acc + beta * D[i*nl+l]

    xorq %r12, %r12              # i = 0
p2_i:
    movq 40(%rbp), %rax          # ni
    cmpq %rax, %r12
    jge p2_done

    # &tmp[i*nj] -> r13
    movq 32(%rbp), %rax          # nj
    movq %r12, %r13
    imulq %rax, %r13
    movq 8(%rbp), %rdx           # tmp base
    leaq (%rdx, %r13, 8), %r13

    # &D[i*nl] -> r14
    movq 16(%rbp), %rax          # nl
    movq %r12, %r14
    imulq %rax, %r14
    movq 120(%rbp), %rdx         # D base
    leaq (%rdx, %r14, 8), %r14

    xorq %r15, %r15              # l = 0
p2_l:
    movq 16(%rbp), %rax          # nl
    cmpq %rax, %r15
    jge p2_l_done

    # Check remaining
    movq %rax, %rdx
    subq %r15, %rdx
    cmpq $4, %rdx
    jl p2_scalar_l

    # Vector path over l
    vxorpd %ymm0, %ymm0, %ymm0   # acc vector
    xorq %rdx, %rdx              # j = 0
p2_j:
    movq 32(%rbp), %rax          # nj
    cmpq %rax, %rdx
    jge p2_j_done

    # tmp[i,j] scalar broadcast
    movq %rdx, %rax
    vbroadcastsd (%r13, %rax, 8), %ymm1   # ymm1 = tmp[i,j]

    # C[j, l..l+3] vector
    movq 16(%rbp), %rcx          # nl
    movq %rdx, %rsi
    imulq %rcx, %rsi             # j*nl
    addq %r15, %rsi              # + l
    movq 112(%rbp), %rdi         # C base
    vmovupd (%rdi, %rsi, 8), %ymm2

    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq %rdx
    jmp p2_j
p2_j_done:

    # D[i, l..l+3] = acc + beta * D[i, l..l+3]
    # r14 -> &D[i*nl]
    vmovupd (%r14, %r15, 8), %ymm3
    vmulpd %ymm7, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r14, %r15, 8)

    addq $4, %r15
    jmp p2_l

p2_scalar_l:
    xorpd %xmm0, %xmm0           # acc = 0
    xorq %rdx, %rdx              # j = 0
p2_sj:
    movq 32(%rbp), %rax
    cmpq %rax, %rdx
    jge p2_sj_done

    movq %rdx, %rax
    movsd (%r13, %rax, 8), %xmm1    # tmp[i,j]

    movq 16(%rbp), %rcx
    movq %rdx, %rsi
    imulq %rcx, %rsi
    addq %r15, %rsi
    movq 112(%rbp), %rdi
    movsd (%rdi, %rsi, 8), %xmm2    # C[j,l]

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp p2_sj
p2_sj_done:
    movsd (%r14, %r15, 8), %xmm3
    mulsd %xmm7, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, (%r14, %r15, 8)

    incq %r15
    jmp p2_l

p2_l_done:
    incq %r12
    jmp p2_i

p2_done:

    # Cleanup
    addq $48, %rsp         # discard saved arg block
    vzeroupper

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size mm2, .-mm2
