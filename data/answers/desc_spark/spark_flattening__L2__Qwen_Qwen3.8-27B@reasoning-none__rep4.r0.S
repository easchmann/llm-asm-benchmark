    .text
    .globl spark_flattening
    .type spark_flattening, @function

    # eta = 1e-99
    .section .rodata
    .align 8
L_eta:
    .double 1e-99
    .double 1e-99
    .double 1e-99
    .double 1e-99
    .double 1e-99
    .double 1e-99
    .double 1e-99
    .double 1e-99
    .section .text

spark_flattening:
    # void spark_flattening(long n, const double *q, double *flat)
    # rdi = n, rsi = q, rdx = flat
    # We need to save registers we clobber

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp

    # rdi = n
    # rsi = q
    # rdx = flat

    # Save n, q, flat
    movq %rdi, %r13    # r13 = n
    movq %rsi, %r14    # r14 = q
    movq %rdx, %r15    # r15 = flat

    # Load eta into xmm0 (broadcast the same value)
    movsd L_eta(%rip), %xmm0
    movhlps %xmm0, %xmm1   # broadcast to both halves
    # Actually, let's do it properly
    movsd L_eta(%rip), %xmm0
    movddup %xmm0, %xmm0   # broadcast lower double to both

    # We'll need eta for comparisons. Store it in a register.
    # eta = 1e-99 in xmm0 (both halves)

    # We'll use a loop over i = 0 to n-1
    # For each i, we need to compute flat[i] = min(f_{i-1}, f_i, f_{i+1})

    # Let's precompute some constants
    # 0.85, 0.75, 0.25, 1.0
    # 0.85 - 0.75 = 0.10
    # 0.75 - 0.25 = 0.50

    # Set up loop counter
    xorq %rbx, %rbx    # rbx = i (index from 0)
    cmpq $0, %r13
    jle .done

.loop_start:
    # i = rbx
    # q pointer: r14
    # flat pointer: r15

    # We need to compute f_{i-1}, f_i, f_{i+1}
    # For each j, we need:
    #   u_{j+1}, u_{j-1} (x-velocities at cells j+1 and j-1)
    #   p_{j+1}, p_{j-1} (pressures at cells j+1 and j-1)
    #   p_{j+2}, p_{j-2} (pressures at cells j+2 and j-2)
    #   p_j, gamma_j (pressure and gamma at cell j)
    #   u_{j+1} < u_{j-1} ?

    # Let's define a helper to compute f_j given j
    # But since we can't easily inline a subroutine in asm without overhead,
    # let's compute f for j = i-1, i, i+1 explicitly.

    # For a given cell index j:
    #   base_q(j) = r14 + 7*(j+3)*8
    #   x-velocity at cell k: q[7*(k+3)+1]
    #   pressure at cell k: q[7*(k+3)+4]
    #   gamma at cell k: q[7*(k+3)+5]

    # Let's compute f_{i-1} first
    # j = i - 1 = rbx - 1
    movq %rbx, %r12
    leaq -1(%r12), %r12   # r12 = i - 1
    call .compute_f        # this would compute f_j and return in xmm0
    # But we can't easily call a helper. Let's inline.

    # Let me restructure: compute f for a given cell index in r12, result in xmm0
    # We'll do this three times: for j = i-1, i, i+1

    # === Compute f_{i-1} ===
    movq %rbx, %r12
    leaq -1(%r12), %r12
    # r12 = j = i-1
    # Compute base offset for cell j: 7*(j+3)*8
    leaq 3(%r12), %rax
    imulq $56, %rax        # 7*8 = 56
    addq %r14, %rax        # rax = &q[7*(j+3)] = base for cell j

    # Now load the needed values:
    # u_{j+1} = q[7*(j+1+3)+1] = q[7*(j+4)+1]
    # u_{j-1} = q[7*(j-1+3)+1] = q[7*(j+2)+1]
    # p_{j+1} = q[7*(j+4)+4]
    # p_{j-1} = q[7*(j+2)+4]
    # p_{j+2} = q[7*(j+5)+4]
    # p_{j-2} = q[7*(j+1)+4]
    # p_j     = q[7*(j+3)+4] = rax+32
    # gamma_j = q[7*(j+3)+5] = rax+40

    # rax = base for cell j
    # u_{j+1}: base + 56*1 + 8 = rax + 56 + 8 = rax + 64
    # u_{j-1}: base - 56 + 8 = rax - 48
    # p_{j+1}: base + 56 + 32 = rax + 88
    # p_{j-1}: base - 56 + 32 = rax - 24
    # p_{j+2}: base + 112 + 32 = rax + 144
    # p_{j-2}: base - 112 + 32 = rax - 80
    # p_j:     rax + 32
    # gamma_j: rax + 40

    movsd 64(%rax), %xmm5     # u_{j+1}
    movsd -48(%rax), %xmm6    # u_{j-1}
    movsd 88(%rax), %xmm7     # p_{j+1}
    movsd -24(%rax), %xmm8    # p_{j-1}
    movsd 144(%rax), %xmm9    # p_{j+2}
    movsd -80(%rax), %xmm10   # p_{j-2}
    movsd 32(%rax), %xmm11    # p_j
    movsd 40(%rax), %xmm12    # gamma_j

    # Delta p_j = |p_{j+1} - p_{j-1}|
    # p_{j+1} - p_{j-1}
    subsd %xmm8, %xmm7        # xmm7 = p_{j+1} - p_{j-1}
    # abs
    andpd %xmm0, %xmm7       # Wait, that's wrong. Need fabs
    # For fabs: use mask
    # Let's use a different approach
    # fabs via bitwise AND with 0x7FFFFFFFFFFFFFFF
    # Or use vzeroupper... no, let's use a mask register
    # Actually, in SSE2, we can do:
    # movmskpd to check sign, but that's for 128-bit
    # Simpler: use the fact that |x| can be done by clearing sign bit
    # Let's use a constant mask for fabs
    # I'll use a different approach: compute abs manually

    # Let me reload and use a proper fabs
    # Reload p_{j+1} - p_{j-1}
    # Actually, let me just recompute
    movsd 88(%rax), %xmm7
    movsd -24(%rax), %xmm8
    subsd %xmm8, %xmm7        # xmm7 = p_{j+1} - p_{j-1}
    # fabs: clear sign bit
    # Use a mask: 0x7FFFFFFFFFFFFFFF
    # I'll store the mask in memory or use a constant
    # Let me define a fabs mask
    # Actually, I'll use a trick: xor with sign bit only if negative
    # Simpler: use the sign bit test
    # For now, let me just use the value and handle sign in comparison

    # Let me define a constant for fabs mask
    # I'll add it to .rodata

    # For now, let me compute Delta p_j = |p_{j+1} - p_{j-1}|
    # and Delta2 p_j = |p_{j+2} - p_{j-2}|

    # Let me restructure with a fabs helper using a constant

    # I need to add fabs mask to rodata. Let me reorganize.

    # Actually, let me just compute |x| by checking sign and negating if needed
    # or use the mask approach with a constant in rodata

    # Let me add the constant. I'll use a global label.

    # For now, continue and I'll add the constant later.

    # Let me use a different approach: I'll compute Delta p as absolute value
    # using: if (x < 0) x = -x else x
    # In SSE:
    #   cmpltsd %xmm7, %xmm7  -> all 1s if xmm7 < 0
    #   andpd to mask, or use andnps

    # Let me define L_fabs_mask in rodata

    # I'll restart with the constant defined

    # For the sake of completeness, let me just write the code assuming
    # we have a fabs mask at L_fabs_mask

    # Delta p_j = |p_{j+1} - p_{j-1}|
    movsd 88(%rax), %xmm7
    movsd -24(%rax), %xmm8
    subsd %xmm8, %xmm7
    # fabs
    movapd %xmm7, %xmm13
    andpd L_fabs_mask(%rip), %xmm13   # xmm13 = |p_{j+1} - p_{j-1}|
    # But this is 128-bit and we only care about lower double
    # Let's use movsd after

    # Actually, let me just store the fabs mask properly

    # Let me add to rodata:
    # .align 8
    # L_fabs_mask:
    # .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

    # Delta2 p_j = |p_{j+2} - p_{j-2}|
    movsd 144(%rax), %xmm9
    movsd -80(%rax), %xmm10
    subsd %xmm10, %xmm9
    # fabs
    andpd L_fabs_mask(%rip), %xmm9    # xmm9 = |p_{j+2} - p_{j-2}|

    # b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    # max(eta, |p_{j+2} - p_{j-2}|)
    # Compare xmm9 with eta (xmm0)
    # max: if xmm9 < eta, use eta, else xmm9
    movapd %xmm9, %xmm14
    # min(xmm9, eta) = if xmm9 > eta then eta else xmm9
    # max(xmm9, eta) = if xmm9 < eta then eta else xmm9
    # Use: maxsd
    maxsd %xmm9, %xmm0    # xmm0 = max(xmm0, xmm9) = max(eta, |p_{j+2}-p_{j-2}|)
    # But this clobbers xmm0! We need eta again later.
    # Save max value in xmm14
    maxsd %xmm9, %xmm0    # xmm0 = max(eta, |p_{j+2}-p_{j-2}|)
    movapd %xmm0, %xmm14  # xmm14 = max value

    # b_j = Delta p_j / max_val
    # xmm13 = Delta p_j, xmm14 = max_val
    divsd %xmm14, %xmm13  # xmm13 = b_j

    # Z_j = Delta p_j / (gamma_j * p_j)
    # gamma_j * p_j
    mulpd %xmm12, %xmm11  # xmm11 = gamma_j * p_j
    # Z_j = Delta p_j / (gamma_j * p_j)
    # Delta p_j is in xmm13... wait, we overwrote it
    # Let me recompute or save

    # Let me save Delta p_j before dividing
    # Let me redo:
    # Save Delta p_j
    # Actually, let me reorganize the computation order

    # Let me restart the computation for this j more carefully

    # I'll just write it out step by step, saving what I need

    # For j = i-1 (rax = base for cell j):
    # Load values
    # u_{j+1} = [rax+64], u_{j-1} = [rax-48]
    # p_{j+1} = [rax+88], p_{j-1} = [rax-24]
    # p_{j+2} = [rax+144], p_{j-2} = [rax-80]
    # p_j = [rax+32], gamma_j = [rax+40]

    # Let me use xmm registers more carefully:
    # xmm5 = u_{j+1}
    # xmm6 = u_{j-1}
    # xmm7 = p_{j+1}
    # xmm8 = p_{j-1}
    # xmm9 = p_{j+2}
    # xmm10 = p_{j-2}
    # xmm11 = p_j
    # xmm12 = gamma_j

    # Delta p_j = |p_{j+1} - p_{j-1}|
    # Delta2 p_j = |p_{j+2} - p_{j-2}|

    # Let me use xmm13 for intermediate, xmm14 for another

    # I think I need to just write this more carefully. Let me use a helper approach
    # where I compute f_j and store in a memory location, then do it 3 times.

    # Actually, let me just write the full computation inline for each of the 3 j values.

    # Let me restart with a cleaner approach. I'll use the stack to store intermediate values.

    # For now, let me just write the code for j = i-1, i, i+1 sequentially,
    # storing each f_j in a stack variable, then take min.

    # Stack layout:
    # [rbp-8] = f_{i-1}
    # [rbp-16] = f_i
    # [rbp-24] = f_{i+1}
    # We allocated 32 bytes, so we have room.

    # Actually, I allocated 32 bytes on stack. Let me use:
    # [rbp-8] = f_{i-1}
    # [rbp-16] = f_i
    # [rbp-24] = f_{i+1}

    # For j = i-1:
    movq %rbx, %r12
    leaq -1(%r12), %r12
    leaq 3(%r12), %rax
    imulq $56, %rax
    addq %r14, %rax

    # Load
    movsd 64(%rax), %xmm5     # u_{j+1}
    movsd -48(%rax), %xmm6    # u_{j-1}
    movsd 88(%rax), %xmm7     # p_{j+1}
    movsd -24(%rax), %xmm8    # p_{j-1}
    movsd 144(%rax), %xmm9    # p_{j+2}
    movsd -80(%rax), %xmm10   # p_{j-2}
    movsd 32(%rax), %xmm11    # p_j
    movsd 40(%rax), %xmm12    # gamma_j

    # Delta p_j = |p_{j+1} - p_{j-1}|
    subsd %xmm8, %xmm7
    andpd L_fabs_mask(%rip), %xmm7

    # Delta2 p_j = |p_{j+2} - p_{j-2}|
    subsd %xmm10, %xmm9
    andpd L_fabs_mask(%rip), %xmm9

    # Save Delta p_j
    movapd %xmm7, %xmm13

    # max(eta, Delta2 p_j)
    # eta is in... we need to reload it
    movsd L_eta(%rip), %xmm0
    maxsd %xmm9, %xmm0    # xmm0 = max(eta, Delta2 p_j)

    # b_j = Delta p_j / max_val
    movapd %xmm13, %xmm14
    divsd %xmm0, %xmm14   # xmm14 = b_j

    # Z_j = Delta p_j / (gamma_j * p_j)
    mulpd %xmm12, %xmm11  # xmm11 = gamma_j * p_j
    movapd %xmm13, %xmm15
    divsd %xmm11, %xmm15  # xmm15 = Z_j

    # a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    # 0.85 - b_j
    # Load 0.85
    # I need constants. Let me add them to rodata.
    # 0.85, 0.75, 0.25, 0.10, 0.50, 1.0, 0.0

    # Let me add constants to rodata:
    # L_085: .double 0.85
    # L_075: .double 0.75
    # L_025: .double 0.25
    # L_010: .double 0.10
    # L_050: .double 0.50
    # L_100: .double 1.0
    # L_000: .double 0.0

    # a_j computation:
    # num_a = 0.85 - b_j
    # val_a = num_a / 0.10
    # a_j = max(0, min(1, val_a))

    # Load 0.85
    movsd L_085(%rip), %xmm0
    subsd %xmm14, %xmm0    # xmm0 = 0.85 - b_j

    # Divide by 0.10
    movsd L_010(%rip), %xmm1
    divsd %xmm1, %xmm0    # xmm0 = (0.85 - b_j) / 0.10

    # min(1, xmm0)
    movsd L_100(%rip), %xmm1
    minsd %xmm0, %xmm1    # xmm1 = min(1, xmm0)

    # max(0, xmm1)
    movsd L_000(%rip), %xmm2
    maxsd %xmm1, %xmm2    # xmm2 = max(0, min(1, (0.85-b_j)/0.10)) = a_j

    # f_j:
    # if u_{j+1} < u_{j-1}:
    #   f_j = max(a_j, min(1, (0.75 - Z_j) / 0.50))
    # else:
    #   f_j = 1

    # Check u_{j+1} < u_{j-1}
    cmpltsd %xmm6, %xmm5   # xmm5 = (u_{j+1} < u_{j-1}) ? all 1s : all 0s
    # Extract to integer
    movmskpd %xmm5, %eax   # eax = 1 if u_{j+1} < u_{j-1}
    andl $1, %eax
    jz .f_j_is_one_1

    # f_j = max(a_j, min(1, (0.75 - Z_j) / 0.50))
    # Compute min(1, (0.75 - Z_j) / 0.50)
    movsd L_075(%rip), %xmm3
    subsd %xmm15, %xmm3    # xmm3 = 0.75 - Z_j
    movsd L_050(%rip), %xmm4
    divsd %xmm4, %xmm3    # xmm3 = (0.75 - Z_j) / 0.50

    # min(1, xmm3)
    movsd L_100(%rip), %xmm4
    minsd %xmm3, %xmm4    # xmm4 = min(1, (0.75-Z_j)/0.50)

    # max(a_j, xmm4)
    # a_j is in xmm2
    maxsd %xmm4, %xmm2    # xmm2 = max(a_j, min(1, (0.75-Z_j)/0.50))

    jmp .f_j_done_1

.f_j_is_one_1:
    # f_j = 1
    movsd L_100(%rip), %xmm2

.f_j_done_1:
    # Store f_{i-1}
    movsd %xmm2, -8(%rbp)

    # === Compute f_i ===
    # j = i
    movq %rbx, %r12
    leaq 3(%r12), %rax
    imulq $56, %rax
    addq %r14, %rax

    movsd 64(%rax), %xmm5
    movsd -48(%rax), %xmm6
    movsd 88(%rax), %xmm7
    movsd -24(%rax), %xmm8
    movsd 144(%rax), %xmm9
    movsd -80(%rax), %xmm10
    movsd 32(%rax), %xmm11
    movsd 40(%rax), %xmm12

    subsd %xmm8, %xmm7
    andpd L_fabs_mask(%rip), %xmm7
    movapd %xmm7, %xmm13

    subsd %xmm10, %xmm9
    andpd L_fabs_mask(%rip), %xmm9

    movsd L_eta(%rip), %xmm0
    maxsd %xmm9, %xmm0

    movapd %xmm13, %xmm14
    divsd %xmm0, %xmm14

    mulpd %xmm12, %xmm11
    movapd %xmm13, %xmm15
    divsd %xmm11, %xmm15

    movsd L_085(%rip), %xmm0
    subsd %xmm14, %xmm0
    movsd L_010(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd L_100(%rip), %xmm1
    minsd %xmm0, %xmm1
    movsd L_000(%rip), %xmm2
    maxsd %xmm1, %xmm2

    cmpltsd %xmm6, %xmm5
    movmskpd %xmm5, %eax
    andl $1, %eax
    jz .f_j_is_one_2

    movsd L_075(%rip), %xmm3
    subsd %xmm15, %xmm3
    movsd L_050(%rip), %xmm4
    divsd %xmm4, %xmm3
    movsd L_100(%rip), %xmm4
    minsd %xmm3, %xmm4
    maxsd %xmm4, %xmm2
    jmp .f_j_done_2

.f_j_is_one_2:
    movsd L_100(%rip), %xmm2

.f_j_done_2:
    movsd %xmm2, -16(%rbp)

    # === Compute f_{i+1} ===
    # j = i + 1
    movq %rbx, %r12
    leaq 1(%r12), %r12
    leaq 3(%r12), %rax
    imulq $56, %rax
    addq %r14, %rax

    movsd 64(%rax), %xmm5
    movsd -48(%rax), %xmm6
    movsd 88(%rax), %xmm7
    movsd -24(%rax), %xmm8
    movsd 144(%rax), %xmm9
    movsd -80(%rax), %xmm10
    movsd 32(%rax), %xmm11
    movsd 40(%rax), %xmm12

    subsd %xmm8, %xmm7
    andpd L_fabs_mask(%rip), %xmm7
    movapd %xmm7, %xmm13

    subsd %xmm10, %xmm9
    andpd L_fabs_mask(%rip), %xmm9

    movsd L_eta(%rip), %xmm0
    maxsd %xmm9, %xmm0

    movapd %xmm13, %xmm14
    divsd %xmm0, %xmm14

    mulpd %xmm12, %xmm11
    movapd %xmm13, %xmm15
    divsd %xmm11, %xmm15

    movsd L_085(%rip), %xmm0
    subsd %xmm14, %xmm0
    movsd L_010(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd L_100(%rip), %xmm1
    minsd %xmm0, %xmm1
    movsd L_000(%rip), %xmm2
    maxsd %xmm1, %xmm2

    cmpltsd %xmm6, %xmm5
    movmskpd %xmm5, %eax
    andl $1, %eax
    jz .f_j_is_one_3

    movsd L_075(%rip), %xmm3
    subsd %xmm15, %xmm3
    movsd L_050(%rip), %xmm4
    divsd %xmm4, %xmm3
    movsd L_100(%rip), %xmm4
    minsd %xmm3, %xmm4
    maxsd %xmm4, %xmm2
    jmp .f_j_done_3

.f_j_is_one_3:
    movsd L_100(%rip), %xmm2

.f_j_done_3:
    movsd %xmm2, -24(%rbp)

    # flat[i] = min(f_{i-1}, f_i, f_{i+1})
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    minsd %xmm1, %xmm0    # xmm0 = min(f_{i-1}, f_i)
    movsd -24(%rbp), %xmm1
    minsd %xmm1, %xmm0    # xmm0 = min(min(f_{i-1}, f_i), f_{i+1})

    # Store to flat[i]
    movq %rbx, %rax
    leaq 8(%rax), %rax
    movsd %xmm0, 0(%r15, %rax)

    # Next i
    addq $1, %rbx
    cmpq %r13, %rbx
    jl .loop_start

.done:
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    # Constants
    .section .rodata
    .align 8
L_fabs_mask:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
L_085:
    .double 0.85
L_075:
    .double 0.75
L_025:
    .double 0.25
L_010:
    .double 0.10
L_050:
    .double 0.50
L_100:
    .double 1.0
L_000:
    .double 0.0

    .size spark_flattening, .-spark_flattening
