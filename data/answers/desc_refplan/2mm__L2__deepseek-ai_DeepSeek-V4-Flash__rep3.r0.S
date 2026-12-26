.globl mm2
.text

.macro BROADCAST_FROM_XMM dst, src
    vbroadcastsd \dst, \src
.endm

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save callee-saved registers
    movq %rdi, %rbx      # ni
    movq %rsi, %rbp      # nj
    movq %rdx, %r12      # nk
    movq %rcx, %r13      # nl
    movq %r8, %r14       # tmp
    movq %r9, %r15       # A

    # Load B, C, D from stack
    movq 56(%rsp), %r10  # B
    movq 64(%rsp), %r11  # C
    movq 72(%rsp), %r12  # D

    # Save original ni? Actually we overwrote rbx with ni, keep that.
    # Reorganize: we now have:
    # rbx = ni, rbp = nj, r12 = nk, r13 = nl
    # r14 = tmp, r15 = A, r10 = B, r11 = C, r12 = D
    # xmm0 = alpha, xmm1 = beta

    # Store beta broadcast to ymm3
    vbroadcastsd %xmm1, %ymm3

    # For now, we will compute tmp = alpha*A*B
    movq %rbp, %r9       # nj
    andq $-4, %r9        # nj & ~3

    xorl %ebx, %ebx      # i = 0
.L1_outer:
    cmpq %rbx, %rdi      # i < ni
    jge .L1_done
    # Compute row start of tmp[i]
    movq %r14, %r13      # base tmp
    movq %rbp, %rax      # nj
    imulq %rbx, %rax
    leaq (%r13,%rax,8), %r13  # tmp + i*nj

    # Zero the tmp row
    xorl %eax, %eax
    movq %rbp, %rcx      # nj
    cmpq $4, %rcx
    jl .L1_zero_scalar
    movq %r9, %rdx       # nj & ~3
    xorl %eax, %eax
.L1_zero_vec:
    cmpq %rdx, %rax
    jge .L1_zero_tail
    vxorps %ymm0, %ymm0, %ymm0
    vmovups %ymm0, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_zero_vec
.L1_zero_tail:
    cmpq %rbp, %rax
    jge .L1_zero_done
    vxorps %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    jmp .L1_zero_tail
.L1_zero_scalar:
    xorl %eax, %eax
.L1_zero_scalar_loop:
    cmpq %rbp, %rax
    jge .L1_zero_done
    vxorps %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    jmp .L1_zero_scalar_loop
.L1_zero_done:

    # Now for k = 0..nk-1
    xorl %ebp, %ebp      # k = 0, but rbp was nj, we need a new register
    # We'll reuse rbp for k, but need to preserve nj. Save nj in r8? we have tmp in r8 originally.
    # Actually we have r14=tmp, r15=A; use r8 for nj now
    # Wait, we overwrote rbp with nj? Let's restart phase 1 properly with register mapping.

    # At this point:
    # rbx = i, r13 = tmp row, r14 = A base, r15 = A base? This is getting messy.
    # Let's restructure the phase1 loop carefully using the plan:

    # We'll set:
    # rbx = i (loop outer)
    # r13 = tmp row pointer
    # r14 = A row pointer
    # rbp = k (loop inner)
    # r15 = B row pointer
    # rax = j
    # r9 = nj & ~3
    # (nj is in original rsi, but we have it saved in r8? Actually we can keep nj in r8)

    # Save original register values for later:
    # push rsi (nj) somewhere? We'll repurpose.

    # Simpler: re-enter phase1 with clean registers.

    # Let's re-enter:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = tmp, r9 = A (but we moved them)

    # We already have them saved in:
    # rbx = ni, rbp = nj, r12 = nk, r13 = nl, r14 = tmp, r15 = A, r10 = B, r11 = C, r12 = D

    # But we need to use rbx as i, and rbp as k, so we need to preserve nj somewhere else.
    # Let's save nj on the stack or in a spare callee-saved, but we are out.

    # Best approach: use r8 as nj (we have tmp in r14, so r8 is free)
    movq %rbp, %r8       # r8 = nj
    movq %r13, %rcx      # rcx = nl (save)
    movq %r12, %rdx      # rdx = nk (save)

    # Now:
    # rbx = ni
    # r8  = nj
    # rdx = nk
    # rcx = nl
    # r14 = tmp
    # r15 = A
    # r10 = B, r11 = C, r12 = D

    # Phase 1: tmp = alpha*A*B
    xorl %ebp, %ebp      # i = 0 (use rbp as i for this phase)
.L1_outer_loop:
    cmpq %rbx, %rbp
    jge .L1_done_phase1

    # Row of tmp
    movq %r14, %r13
    movq %r8, %rax
    imulq %rbp, %rax
    leaq (%r13,%rax,8), %r13   # tmp + i*nj

    # Zero row
    xorl %eax, %eax
    cmpq $4, %r8
    jl .L1_zer_scalar
    movq %r8, %r9
    andq $-4, %r9
.L1_zer_vec:
    cmpq %r9, %rax
    jge .L1_zer_tail
    vxorps %ymm0, %ymm0, %ymm0
    vmovups %ymm0, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_zer_vec
.L1_zer_tail:
    cmpq %r8, %rax
    jge .L1_zer_done
    vxorps %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    jmp .L1_zer_tail
.L1_zer_scalar:
    xorl %eax, %eax
.L1_zer_scalar_loop:
    cmpq %r8, %rax
    jge .L1_zer_done
    vxorps %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    jmp .L1_zer_scalar_loop
.L1_zer_done:

    # Row of A
    movq %r15, %r14
    movq %rdx, %rax
    imulq %rbp, %rax
    leaq (%r14,%rax,8), %r14   # A + i*nk

    # k loop
    xorl %ebp, %ebp      # k = 0 (but rbp is used for i! We need separate)
    # We'll use rsi as k since we have nj in r8 (and rsi is free now)
    xorl %esi, %esi      # k = 0
.L1_k_loop:
    cmpq %rdx, %rsi      # k < nk
    jge .L1_next_i

    # s = alpha * A[i][k]
    movq (%r14,%rsi,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # B row k
    movq %r10, %r15
    movq %r8, %rax
    imulq %rsi, %rax
    leaq (%r15,%rax,8), %r15   # B + k*nj

    # j loop
    xorl %eax, %eax      # j = 0
    movq %r8, %r9
    andq $-4, %r9        # nj & ~3

    cmpq $4, %r8
    jl .L1_scalar_tail

.L1_vec_loop:
    cmpq %r9, %rax
    jge .L1_scalar_tail
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_vec_loop

.L1_scalar_tail:
    cmpq %r8, %rax
    jge .L1_k_next
    movsd (%r13,%rax,8), %xmm4
    movsd (%r15,%rax,8), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp .L1_scalar_tail

.L1_k_next:
    incq %rsi
    jmp .L1_k_loop

.L1_next_i:
    incq %rbp
    jmp .L1_outer_loop

.L1_done_phase1:
    # Phase 2: D = beta*D + tmp*C
    # Now: rbx = ni, r8 = nj, rdx = nk, rcx = nl, r14 = tmp, r15 = A (not needed), r10 = B (not needed), r11 = C, r12 = D
    # Keep r8 = nj, rcx = nl, r13 = tmp row pointer, r14 = D row pointer

    xorl %ebp, %ebp      # i = 0
    movq %rcx, %r9       # r9 = nl & ~3
    andq $-4, %r9

.L2_outer:
    cmpq %rbx, %rbp
    jge .L2_done

    # tmp row i
    movq %r14, %r13
    movq %r8, %rax
    imulq %rbp, %rax
    leaq (%r13,%rax,8), %r13   # tmp + i*nj

    # D row i
    movq %r12, %r14
    movq %rcx, %rax
    imulq %rbp, %rax
    leaq (%r14,%rax,8), %r14   # D + i*nl

    # Scale D row by beta
    xorl %eax, %eax
    cmpq $4, %rcx
    jl .L2_scale_scalar
    movq %r9, %rdi
.L2_scale_vec:
    cmpq %rdi, %rax
    jge .L2_scale_tail
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_scale_vec
.L2_scale_tail:
    cmpq %rcx, %rax
    jge .L2_scale_done
    movsd (%r14,%rax,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .L2_scale_tail
.L2_scale_scalar:
    xorl %eax, %eax
.L2_scale_scalar_loop:
    cmpq %rcx, %rax
    jge .L2_scale_done
    movsd (%r14,%rax,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .L2_scale_scalar_loop
.L2_scale_done:

    # j loop over nj
    xorl %esi, %esi      # j = 0
.L2_j_loop:
    cmpq %r8, %rsi
    jge .L2_next_i

    # broadcast tmp[i][j]
    movsd (%r13,%rsi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row j
    movq %r11, %r15
    movq %rcx, %rax
    imulq %rsi, %rax
    leaq (%r15,%rax,8), %r15   # C + j*nl

    # l loop
    xorl %eax, %eax
    cmpq $4, %rcx
    jl .L2_scalar_tail

    movq %r9, %rdi
.L2_vec_loop:
    cmpq %rdi, %rax
    jge .L2_scalar_tail
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_vec_loop

.L2_scalar_tail:
    cmpq %rcx, %rax
    jge .L2_j_next
    movsd (%r14,%rax,8), %xmm4
    movsd (%r15,%rax,8), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .L2_scalar_tail

.L2_j_next:
    incq %rsi
    jmp .L2_j_loop

.L2_next_i:
    incq %rbp
    jmp .L2_outer

.L2_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
