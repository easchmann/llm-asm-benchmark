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

    movsd -24(%r8), %xmm7       # p_{i-1}
    movsd 32(%r8), %xmm8        # p_i
    movsd 88(%r8), %xmm9        # p_{i+1}
    movsd -80(%r8), %xmm10      # p_{i-2}
    movsd 144(%r8), %xmm11      # p_{i+2}
    movsd 8(%r8), %xmm12        # u_i
    movsd 64(%r8), %xmm13       # u_{i+1}
    movsd 40(%r8), %xmm14       # gamma_i

    # Delta p_i = |p_{i+1} - p_{i-1}|
    subsd %xmm7, %xmm9          # xmm9 = p_{i+1} - p_{i-1}
    # Absolute value: AND with mask that clears sign bit
    # But we need a proper abs. Use: if negative, negate.
    # Alternative: use the sign bit trick
    # Let's use a simpler approach with compare and conditional move

    # Save Delta p_i computation:
    movsd %xmm9, %xmm15         # temp
    andpd .Labs_mask(%rip), %xmm15  # xmm15 = |xmm9| (clear sign bit)
    # But this doesn't work for negative numbers correctly with just AND
    # Actually, for doubles, abs can be done by clearing the sign bit:
    # if x >= 0, abs(x) = x
    # if x < 0, abs(x) = -x
    # The AND trick works: abs(x) = x & 0x7FFFFFFFFFFFFFFF only if x >= 0
    # For x < 0, we need to negate.
    # Let's use comisd and conditional move

    # Better approach for absolute value:
    # xmm15 = |xmm9|
    # Method: 
    #   movapd %xmm9, %xmm15
    #   movapd .Labs_mask(%rip), %xmm16  
    #   andpd %xmm16, %xmm15
    # But this only works if we handle the sign correctly.
    
    # Actually, the simplest correct way:
    # If xmm9 < 0, negate it, else keep it.
    comisd %xmm1, %xmm9         # compare xmm9 with 0.0
    jns .Ldp_nonneg             # if xmm9 >= 0, it's already non-negative
    # xmm9 is negative, negate it
    # negsd doesn't exist, so: 0 - xmm9
    subsd %xmm9, %xmm1          # xmm1 = 0 - xmm9 = |xmm9| (but we clobbered xmm1!)
    # Need to restore xmm1
    movsd .Lzero(%rip), %xmm1
    movsd %xmm1, %xmm9          # no, this is wrong
.Ldp_nonneg:
    # This approach is getting messy. Let me use a different strategy.
    # Use AND with mask for absolute value - this works correctly:
    # For a double, the absolute value is obtained by clearing the sign bit.
    # This is mathematically correct for all finite doubles and +/-0.
    # For -0.0, it gives +0.0, which is fine.
    # For -inf, it gives +inf, which is fine.
    # So: abs(x) = x & 0x7FFFFFFFFFFFFFFF

    # Let me restart the Delta p computation properly.
    # Reload or recompute
    movsd 88(%r8), %xmm9        # p_{i+1}
    movsd -24(%r8), %xmm7       # p_{i-1}
    subsd %xmm7, %xmm9          # p_{i+1} - p_{i-1}
    # abs using AND
    andpd .Labs_mask(%rip), %xmm9   # xmm9 = |p_{i+1} - p_{i-1}| = Delta p_i

    # |p_{i+2} - p_{i-2}|
    subsd %xmm10, %xmm11        # xmm11 = p_{i+2} - p_{i-2}
    andpd .Labs_mask(%rip), %xmm11  # xmm11 = |p_{i+2} - p_{i-2}|

    # b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    # max(eta, xmm11)
    comisd %xmm0, %xmm11        # compare xmm11 with eta
    jae .Lden_ge_eta            # if xmm11 >= eta, use xmm11
    movsd %xmm0, %xmm11         # else use eta
.Lden_ge_eta:
    divsd %xmm11, %xmm9         # xmm9 = b_i = Delta p_i / max(eta, |...|)

    # a_i = max(0, min(1, (0.85 - b_i) / 0.10))
    # Save b_i for potential use, but we just need (0.85 - b_i) / 0.10
    movsd %xmm3, %xmm15         # xmm15 = 0.85
    subsd %xmm9, %xmm15         # xmm15 = 0.85 - b_i
    divsd %xmm6, %xmm15         # xmm15 = (0.85 - b_i) / 0.10
    # Clamp to [0, 1]
    comisd %xmm1, %xmm15        # compare with 0
    jb .Lclamp_a_zero
    comisd %xmm2, %xmm15        # compare with 1
    jbe .Lclamp_a_done
    movsd %xmm2, %xmm15         # set to 1
.Lclamp_a_done:
    jmp .La_done
.Lclamp_a_zero:
    movsd %xmm1, %xmm15         # set to 0
.La_done:
    # xmm15 = a_i

    # Z_i = Delta p_i / (gamma_i * p_i)
    # We need Delta p_i again, but we can recompute or save it.
    # Let me save it earlier. Actually, let me reload and recompute.
    # Or better: save Delta p_i before it gets overwritten.
    # Let me restructure: compute Delta p_i once and save.

    # Actually, let me just recompute Delta p_i for Z_i
    movsd 88(%r8), %xmm9        # p_{i+1}
    movsd -24(%r8), %xmm7       # p_{i-1}
    subsd %xmm7, %xmm9          # p_{i+1} - p_{i-1}
    andpd .Labs_mask(%rip), %xmm9   # Delta p_i

    # gamma_i * p_i
    mulsd %xmm8, %xmm14         # xmm14 = gamma_i * p_i
    divsd %xmm14, %xmm9         # xmm9 = Z_i = Delta p_i / (gamma_i * p_i)

    # Check if u_{i+1} < u_i
    comisd %xmm12, %xmm13       # compare u_{i+1} with u_i
    jae .Lf_is_one              # if u_{i+1} >= u_i, f_i = 1

    # f_i = max(a_i, min(1, (0.75 - Z_i) / 0.50))
    # Note: the formula says min(1, ...) but not max(0, ...). 
    # Looking at the spec: "f_i = max(a_i, min(1, (0.75 - Z_i) / (0.75 - 0.25)))"
    # So it's min(1, ...), not clamped to 0. But let me re-read.
    # "f_i = max(a_i, min(1, (0.75 - Z_i) / (0.75 - 0.25)))"
    # So: inner = (0.75 - Z_i) / 0.50, then min(1, inner), then max(a_i, that result)
    # No lower bound clamp of 0 on the inner value before min with 1.

    movsd %xmm4, %xmm10         # xmm10 = 0.75
    subsd %xmm9, %xmm10         # xmm10 = 0.75 - Z_i
    divsd %xmm5, %xmm10         # xmm10 = (0.75 - Z_i) / 0.50
    # min(1, xmm10)
    comisd %xmm2, %xmm10        # compare with 1
    jbe .Lmin_z_done            # if xmm10 <= 1, keep it
    movsd %xmm2, %xmm10         # else set to 1
.Lmin_z_done:
    # xmm10 = min(1, (0.75 - Z_i) / 0.50)
    # f_i = max(a_i, xmm10) where a_i is in xmm15
    comisd %xmm15, %xmm10       # compare xmm10 with a_i
    jae .Lf_use_z               # if xmm10 >= a_i, use xmm10
    movsd %xmm15, %xmm10        # else use a_i
.Lf_use_z:
    # xmm10 = f_i
    jmp .Lstore_f
.Lf_is_one:
    movsd %xmm2, %xmm10         # f_i = 1.0

.Lstore_f:
    # Store flat[i]
    movq %r15, %rax
    shlq $3, %rax
    addq %r14, %rax
    movsd %xmm10, (%rax)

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
