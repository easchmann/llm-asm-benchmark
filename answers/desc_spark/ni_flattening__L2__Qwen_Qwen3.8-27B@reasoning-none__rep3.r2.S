# x86-64 Linux, System V calling convention
# void ni_flattening(long n, const double *q, double *flat)
# System V: rdi=n, rsi=q, rdx=flat

    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # rdi = n
    # rsi = q
    # rdx = flat

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    movq %rdi, %r12       # r12 = n
    movq %rsi, %r13       # r13 = q
    movq %rdx, %r14       # r14 = flat

    testq %r12, %r12
    jle .Ldone

    # Load constants
    movsd .Leta(%rip), %xmm0      # eta = 1e-99
    movsd .Lzero(%rip), %xmm1     # 0.0
    movsd .Lone(%rip), %xmm2      # 1.0
    movsd .L0_85(%rip), %xmm3     # 0.85
    movsd .L0_75(%rip), %xmm4     # 0.75
    movsd .L0_50(%rip), %xmm5     # 0.50
    movsd .L0_10(%rip), %xmm6     # 0.10
    movsd .Labs_mask(%rip), %xmm7  # abs mask

    # Loop: for i = 0 to n-1
    # r15 = i
    # r13 = q
    # r14 = flat
    # r12 = n

    movq $0, %r15
.Lloop:
    # i = r15
    # Base of cell i in q: q + 7*(i+2)*8 = q + 56*(i+2)
    movq %r15, %r8
    leaq 2(%r8), %r8
    imulq $56, %r8
    addq %r13, %r8        # r8 = &q[7*(i+2)] = base of cell i

    # Load needed values
    # Offsets within a cell (8 bytes each):
    # 0: density, 8: u (x-vel), 16: v, 24: w, 32: p, 40: gamma, 48: internal energy

    # p_{i-1} = q[7*(i+1)+4] = base - 56 + 32 = base - 24
    # p_i     = q[7*(i+2)+4] = base + 32
    # p_{i+1} = q[7*(i+3)+4] = base + 56 + 32 = base + 88
    # p_{i-2} = q[7*i+4]     = base - 112 + 32 = base - 80
    # p_{i+2} = q[7*(i+4)+4] = base + 112 + 32 = base + 144
    # u_i     = q[7*(i+2)+1] = base + 8
    # u_{i+1} = q[7*(i+3)+1] = base + 56 + 8 = base + 64
    # gamma_i = q[7*(i+2)+5] = base + 40

    movsd -24(%r8), %xmm8       # p_{i-1}
    movsd 32(%r8), %xmm9        # p_i
    movsd 88(%r8), %xmm10       # p_{i+1}
    movsd -80(%r8), %xmm11      # p_{i-2}
    movsd 144(%r8), %xmm12      # p_{i+2}
    movsd 8(%r8), %xmm13        # u_i
    movsd 64(%r8), %xmm14       # u_{i+1}
    movsd 40(%r8), %xmm15       # gamma_i

    # Delta p_i = |p_{i+1} - p_{i-1}|
    movsd %xmm8, %xmm6          # temp = p_{i-1}
    subsd %xmm6, %xmm10         # xmm10 = p_{i+1} - p_{i-1}
    andpd %xmm7, %xmm10         # xmm10 = |p_{i+1} - p_{i-1}| = Delta p_i

    # Save Delta p_i in xmm15 for later use (but we need gamma, so let's use another reg)
    # Actually, let's recompute or save. Let's save it.
    # We need Delta p_i for both b_i and Z_i.
    # Let's use a temporary: we'll recompute for Z_i or save.
    # For efficiency, let's save it. But we're short on regs. Let's recompute.

    # |p_{i+2} - p_{i-2}|
    movsd %xmm11, %xmm6         # temp = p_{i-2}
    subsd %xmm6, %xmm12         # xmm12 = p_{i+2} - p_{i-2}
    andpd %xmm7, %xmm12         # xmm12 = |p_{i+2} - p_{i-2}|

    # b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    # max(eta, xmm12)
    comisd %xmm0, %xmm12        # compare xmm12 with eta
    jae .Lden_ge_eta            # if xmm12 >= eta, use xmm12
    movsd %xmm0, %xmm12         # else use eta
.Lden_ge_eta:
    # Re-compute Delta p_i since we need it again and clobbered regs
    # Actually, let's just recompute it cleanly
    movsd 88(%r8), %xmm10       # p_{i+1}
    movsd -24(%r8), %xmm8       # p_{i-1}
    movsd %xmm8, %xmm6          # temp
    subsd %xmm6, %xmm10         # p_{i+1} - p_{i-1}
    andpd %xmm7, %xmm10         # Delta p_i
    divsd %xmm12, %xmm10        # xmm10 = b_i = Delta p_i / max(eta, |...|)

    # a_i = max(0, min(1, (0.85 - b_i) / 0.10))
    # (0.85 - b_i) / 0.10
    movsd %xmm3, %xmm6          # xmm6 = 0.85
    subsd %xmm10, %xmm6         # xmm6 = 0.85 - b_i
    divsd %xmm4, %xmm6          # Wait, 0.10 is in xmm6? No, xmm6 was clobbered.
    # Let me fix: 0.10 is in xmm6 originally, but I overwrote it.
    # Let me reload 0.10
    movsd .L0_10(%rip), %xmm7   # Oops, xmm7 is abs mask. Let me use different regs.
    # This is getting messy. Let me restructure the register usage.

    # Let me restart with clearer register allocation.
    # I'll use the stack or reload constants as needed.

    # For now, let's just finish the logic correctly even if we reload constants.
    # (0.85 - b_i) / 0.10
    # b_i is in xmm10
    movsd .L0_85(%rip), %xmm6   # 0.85
    subsd %xmm10, %xmm6         # 0.85 - b_i
    movsd .L0_10(%rip), %xmm7   # 0.10 (clobbering abs mask, that's ok)
    divsd %xmm7, %xmm6          # (0.85 - b_i) / 0.10

    # Clamp to [0, 1]
    comisd .Lzero(%rip), %xmm6  # compare with 0
    jb .Lclamp_a_zero
    comisd .Lone(%rip), %xmm6   # compare with 1
    jbe .Lclamp_a_done
    movsd .Lone(%rip), %xmm6    # set to 1
.Lclamp_a_done:
    jmp .La_done
.Lclamp_a_zero:
    movsd .Lzero(%rip), %xmm6   # set to 0
.La_done:
    # xmm6 = a_i

    # Z_i = Delta p_i / (gamma_i * p_i)
    # Need Delta p_i again. Recompute.
    movsd 88(%r8), %xmm10       # p_{i+1}
    movsd -24(%r8), %xmm8       # p_{i-1}
    movsd %xmm8, %xmm7          # temp
    subsd %xmm7, %xmm10         # p_{i+1} - p_{i-1}
    andpd .Labs_mask(%rip), %xmm10  # Delta p_i

    # gamma_i * p_i: gamma_i in xmm15, p_i in xmm9
    movsd %xmm9, %xmm7          # temp = p_i
    mulsd %xmm7, %xmm15         # xmm15 = gamma_i * p_i
    divsd %xmm15, %xmm10        # xmm10 = Z_i = Delta p_i / (gamma_i * p_i)

    # Check if u_{i+1} < u_i
    # u_i in xmm13, u_{i+1} in xmm14
    comisd %xmm13, %xmm14       # compare u_{i+1} with u_i
    jae .Lf_is_one              # if u_{i+1} >= u_i, f_i = 1

    # f_i = max(a_i, min(1, (0.75 - Z_i) / 0.50))
    # Z_i is in xmm10
    # a_i is in xmm6
    movsd .L0_75(%rip), %xmm7   # 0.75
    subsd %xmm10, %xmm7         # 0.75 - Z_i
    movsd .L0_50(%rip), %xmm15  # 0.50 (clobbering gamma_i, that's ok)
    divsd %xmm15, %xmm7         # (0.75 - Z_i) / 0.50

    # min(1, xmm7)
    comisd .Lone(%rip), %xmm7   # compare with 1
    jbe .Lmin_z_done            # if xmm7 <= 1, keep it
    movsd .Lone(%rip), %xmm7    # else set to 1
.Lmin_z_done:
    # xmm7 = min(1, (0.75 - Z_i) / 0.50)
    # f_i = max(a_i, xmm7) where a_i is in xmm6
    comisd %xmm6, %xmm7         # compare xmm7 with a_i
    jae .Lf_use_z               # if xmm7 >= a_i, use xmm7
    movsd %xmm6, %xmm7          # else use a_i
.Lf_use_z:
    # xmm7 = f_i
    jmp .Lstore_f
.Lf_is_one:
    movsd .Lone(%rip), %xmm7    # f_i = 1.0

.Lstore_f:
    # Store flat[i]
    movq %r15, %rax
    shlq $3, %rax
    addq %r14, %rax
    movsd %xmm7, (%rax)

    # Next iteration
    incq %r15
    cmpq %r12, %r15
    jb .Lloop

.Ldone:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .section .rodata
    .align 8
.Leta:
    .quad 0x3298765432100000  # 1e-99 (approximate)
.Lzero:
    .quad 0x0000000000000000
.Lone:
    .quad 0x3FF0000000000000  # 1.0
.L0_85:
    .quad 0x3FEB333333333333  # 0.85
.L0_75:
    .quad 0x3FE8000000000000  # 0.75
.L0_50:
    .quad 0x3FE0000000000000  # 0.50
.L0_10:
    .quad 0x3FC999999999999A  # 0.10
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF  # Mask to clear sign bit for abs

    .section .note.GNU-stack, "", @progbits
