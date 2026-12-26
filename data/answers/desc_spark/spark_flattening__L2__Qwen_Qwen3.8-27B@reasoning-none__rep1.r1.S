# x86-64 Linux, AT&T syntax
# void spark_flattening(long n, const double *q, double *flat)
# System V calling convention: n in %rdi, q in %rsi, flat in %rdx

    .text
    .globl spark_flattening
    .type spark_flattening, @function

    .section .rodata
.LC_abs_mask:   .quad  0x7FFFFFFFFFFFFFFF   # mask to clear sign bit (abs)
.LC_eta:        .double 1e-99
.LC_085:        .double 0.85
.LC_010:        .double 0.10
.LC_075:        .double 0.75
.LC_050:        .double 0.50
.LC_one:        .double 1.0
.LC_zero:       .double 0.0
    .section .text

spark_flattening:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # Arguments
    movq    %rdi, %r14          # r14 = n
    movq    %rsi, %r15          # r15 = q
    movq    %rdx, %r12          # r12 = flat

    # Load constants
    movsd   .LC_abs_mask(%rip), %xmm15   # abs mask
    movsd   .LC_eta(%rip), %xmm10        # eta
    movsd   .LC_085(%rip), %xmm11        # 0.85
    movsd   .LC_010(%rip), %xmm12        # 0.10
    movsd   .LC_075(%rip), %xmm13        # 0.75
    movsd   .LC_050(%rip), %xmm14        # 0.50
    movsd   .LC_one(%rip), %xmm9         # 1.0
    movsd   .LC_zero(%rip), %xmm8        # 0.0

    # If n <= 0, return
    cmpq    $0, %r14
    jle     .Ldone

    # Loop over i = 0 to n-1
    xorl    %ebx, %ebx              # ebx = i

.Lloop:
    # Compute base offset for cell i: 7*(i+3)
    movq    %rbx, %r13
    leaq    3(%r13), %r13
    imulq   $7, %r13                 # r13 = 7*(i+3)

    # Compute f_{i-1}, f_i, f_{i+1}
    # We'll compute each into a register, then take min

    # ---- j = i-1 ----
    # Offsets relative to r15 (q base), using r13 = 7*(i+3) as "cell i base"
    # p[k] is at q + 7*(k+3) + 4
    # For j = i-1:
    #   p[j+1] = p[i]      -> cell i:   offset r13 + 4
    #   p[j-1] = p[i-2]    -> cell i-2: offset r13 - 14 + 4 = r13 - 10
    #   p[j+2] = p[i+1]    -> cell i+1: offset r13 + 7 + 4 = r13 + 11
    #   p[j-2] = p[i-3]    -> cell i-3: offset r13 - 21 + 4 = r13 - 17
    #   gamma[j] = gamma[i-1] -> cell i-1: offset r13 - 7 + 5 = r13 - 2
    #   p[j] = p[i-1]       -> cell i-1: offset r13 - 7 + 4 = r13 - 3
    #   u[j+1] = u[i]       -> cell i:   offset r13 + 1
    #   u[j-1] = u[i-2]     -> cell i-2: offset r13 - 14 + 1 = r13 - 13

    movsd   4(%r15,%r13), %xmm0      # p[i]
    movsd   -10(%r15,%r13), %xmm1    # p[i-2]
    movsd   11(%r15,%r13), %xmm2     # p[i+1]
    movsd   -17(%r15,%r13), %xmm3    # p[i-3]
    movsd   -2(%r15,%r13), %xmm4     # gamma[i-1]
    movsd   -3(%r15,%r13), %xmm5     # p[i-1]
    movsd   1(%r15,%r13), %xmm6      # u[i]
    movsd   -13(%r15,%r13), %xmm7    # u[i-2]

    # dp = |p[i] - p[i-2]|
    subsd   %xmm1, %xmm0
    andpd   %xmm15, %xmm0            # dp in xmm0
    movsd   %xmm0, %xmm16            # save dp

    # dp2 = |p[i+1] - p[i-3]|
    subsd   %xmm3, %xmm2
    andpd   %xmm15, %xmm2            # dp2 in xmm2

    # b = dp / max(eta, dp2)
    # max(eta, dp2)
    movsd   %xmm2, %xmm17
    comisd  %xmm17, %xmm10
    ja      .Ljm1_max_eta
    maxsd   %xmm17, %xmm10           # xmm10 = max(eta, dp2)
    jmp     .Ljm1_max_done
.Ljm1_max_eta:
    movsd   %xmm17, %xmm10           # xmm10 = eta
.Ljm1_max_done:
    divsd   %xmm10, %xmm16           # xmm16 = b

    # Z = dp / (gamma * p)
    mulsd   %xmm4, %xmm5             # xmm5 = gamma[i-1] * p[i-1]
    movsd   %xmm16, %xmm18           # save b in xmm18
    # Wait, xmm16 was dp, now it's b. We need dp for Z.
    # Let me reload dp or save it properly.
    # Actually, xmm0 still has dp. Let me use xmm0 for dp.
    divsd   %xmm5, %xmm0             # xmm0 = Z

    # a = max(0, min(1, (0.85 - b) / 0.10))
    # b is in xmm18 (saved above, but we just moved xmm16 to xmm18, then divided)
    # Let me redo: save dp in a separate reg.
    # Actually, let me recompute cleanly.

    # Let me restart this section with clearer register usage.
    # I'll use a different approach: compute each f_j into xmm16, then save to stack.

    # This is getting too complex. Let me use a simpler strategy:
    # Compute f_{i-1}, save to [rsp+0]
    # Compute f_i, save to [rsp+8]
    # Compute f_{i+1}, save to [rsp+16]
    # Then min of the three, store to flat[i]

    # Let me redo the entire loop body with stack saves.

    # For now, let me just compute one f_j as a template.

    # I'll define a pattern for computing f_j given the 8 loaded values.
    # But since we have only 16 xmm regs, I'll inline each case.

    # Let me try a different approach: compute f_j into xmm16, then immediately
    # save it to stack.

    # ---- Recompute f_{i-1} cleanly ----
    # Values already loaded in xmm0-xmm7 above
    # dp in xmm0, dp2 in xmm2
    movsd   %xmm0, %xmm16            # xmm16 = dp
    # dp2 in xmm2
    # b = dp / max(eta, dp2)
    movsd   %xmm2, %xmm17
    comisd  %xmm17, %xmm10
    ja      .Ljm1_b_eta
    maxsd   %xmm17, %xmm10
    jmp     .Ljm1_b_done
.Ljm1_b_eta:
    movsd   %xmm17, %xmm10
.Ljm1_b_done:
    divsd   %xmm10, %xmm16           # xmm16 = b
    movsd   %xmm16, %xmm17           # save b

    # Z = dp / (gamma * p) = xmm0 / (xmm4 * xmm5)
    mulsd   %xmm4, %xmm5             # xmm5 = gamma*p
    divsd   %xmm5, %xmm0             # xmm0 = Z

    # a = max(0, min(1, (0.85 - b) / 0.10))
    # b in xmm17
    movsd   %xmm17, %xmm18
    subsd   %xmm18, %xmm11           # xmm11 = 0.85 - b
    divsd   %xmm12, %xmm11           # xmm11 = (0.85-b)/0.10
    minsd   %xmm9, %xmm11            # xmm11 = min(1, ...)
    maxsd   %xmm8, %xmm11            # xmm11 = a = max(0, ...)

    # z_part = min(1, (0.75 - Z) / 0.50)
    # Z in xmm0
    movsd   %xmm0, %xmm18
    subsd   %xmm18, %xmm13           # xmm13 = 0.75 - Z
    divsd   %xmm14, %xmm13           # xmm13 = (0.75-Z)/0.50
    minsd   %xmm9, %xmm13            # xmm13 = z_part

    # f_{i-1} = (u[i] < u[i-2]) ? max(a, z_part) : 1
    # u[i] in xmm6, u[i-2] in xmm7
    comisd  %xmm7, %xmm6
    jb      .Ljm1_use_max
    movsd   %xmm9, %xmm16            # f = 1
    jmp     .Ljm1_done
.Ljm1_use_max:
    maxsd   %xmm13, %xmm11           # xmm11 = max(a, z_part)
    movsd   %xmm11, %xmm16           # f = xmm11
.Ljm1_done:
    movsd   %xmm16, 16(%rsp)         # save f_{i-1} to stack

    # ---- j = i ----
    # Offsets:
    #   p[j+1] = p[i+1]    -> r13 + 11
    #   p[j-1] = p[i-1]    -> r13 - 3
    #   p[j+2] = p[i+2]    -> r13 + 18
    #   p[j-2] = p[i-2]    -> r13 - 10
    #   gamma[j] = gamma[i] -> r13 + 5
    #   p[j] = p[i]         -> r13 + 4
    #   u[j+1] = u[i+1]     -> r13 + 8
    #   u[j-1] = u[i-1]     -> r13 - 6

    movsd   11(%r15,%r13), %xmm0     # p[i+1]
    movsd   -3(%r15,%r13), %xmm1     # p[i-1]
    movsd   18(%r15,%r13), %xmm2     # p[i+2]
    movsd   -10(%r15,%r13), %xmm3    # p[i-2]
    movsd   5(%r15,%r13), %xmm4      # gamma[i]
    movsd   4(%r15,%r13), %xmm5      # p[i]
    movsd   8(%r15,%r13), %xmm6      # u[i+1]
    movsd   -6(%r15,%r13), %xmm7     # u[i-1]

    # dp = |p[i+1] - p[i-1]|
    subsd   %xmm1, %xmm0
    andpd   %xmm15, %xmm0            # dp in xmm0
    movsd   %xmm0, %xmm16            # save dp

    # dp2 = |p[i+2] - p[i-2]|
    subsd   %xmm3, %xmm2
    andpd   %xmm15, %xmm2            # dp2 in xmm2

    # b = dp / max(eta, dp2)
    movsd   %xmm2, %xmm17
    comisd  %xmm17, %xmm10
    ja      .Lj0_b_eta
    maxsd   %xmm17, %xmm10
    jmp     .Lj0_b_done
.Lj0_b_eta:
    movsd   %xmm17, %xmm10
.Lj0_b_done:
    divsd   %xmm10, %xmm16           # xmm16 = b
    movsd   %xmm16, %xmm17           # save b

    # Z = dp / (gamma * p)
    mulsd   %xmm4, %xmm5             # gamma*p
    divsd   %xmm5, %xmm0             # Z in xmm0

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd   %xmm17, %xmm18
    subsd   %xmm18, %xmm11
    divsd   %xmm12, %xmm11
    minsd   %xmm9, %xmm11
    maxsd   %xmm8, %xmm11            # a in xmm11

    # z_part = min(1, (0.75 - Z) / 0.50)
    movsd   %xmm0, %xmm18
    subsd   %xmm18, %xmm13
    divsd   %xmm14, %xmm13
    minsd   %xmm9, %xmm13            # z_part in xmm13

    # f_i = (u[i+1] < u[i-1]) ? max(a, z_part) : 1
    comisd  %xmm7, %xmm6
    jb      .Lj0_use_max
    movsd   %xmm9, %xmm16
    jmp     .Lj0_done
.Lj0_use_max:
    maxsd   %xmm13, %xmm11
    movsd   %xmm11, %xmm16
.Lj0_done:
    movsd   %xmm16, 24(%rsp)         # save f_i

    # ---- j = i+1 ----
    # Offsets:
    #   p[j+1] = p[i+2]    -> r13 + 18
    #   p[j-1] = p[i]      -> r13 + 4
    #   p[j+2] = p[i+3]    -> r13 + 25
    #   p[j-2] = p[i-1]    -> r13 - 3
    #   gamma[j] = gamma[i+1] -> r13 + 12
    #   p[j] = p[i+1]       -> r13 + 11
    #   u[j+1] = u[i+2]     -> r13 + 15
    #   u[j-1] = u[i]       -> r13 + 1

    movsd   18(%r15,%r13), %xmm0     # p[i+2]
    movsd   4(%r15,%r13), %xmm1      # p[i]
    movsd   25(%r15,%r13), %xmm2     # p[i+3]
    movsd   -3(%r15,%r13), %xmm3     # p[i-1]
    movsd   12(%r15,%r13), %xmm4     # gamma[i+1]
    movsd   11(%r15,%r13), %xmm5     # p[i+1]
    movsd   15(%r15,%r13), %xmm6     # u[i+2]
    movsd   1(%r15,%r13), %xmm7      # u[i]

    # dp = |p[i+2] - p[i]|
    subsd   %xmm1, %xmm0
    andpd   %xmm15, %xmm0            # dp in xmm0
    movsd   %xmm0, %xmm16

    # dp2 = |p[i+3] - p[i-1]|
    subsd   %xmm3, %xmm2
    andpd   %xmm15, %xmm2            # dp2 in xmm2

    # b = dp / max(eta, dp2)
    movsd   %xmm2, %xmm17
    comisd  %xmm17, %xmm10
    ja      .Ljp1_b_eta
    maxsd   %xmm17, %xmm10
    jmp     .Ljp1_b_done
.Ljp1_b_eta:
    movsd   %xmm17, %xmm10
.Ljp1_b_done:
    divsd   %xmm10, %xmm16           # b in xmm16
    movsd   %xmm16, %xmm17

    # Z = dp / (gamma * p)
    mulsd   %xmm4, %xmm5
    divsd   %xmm5, %xmm0             # Z in xmm0

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd   %xmm17, %xmm18
    subsd   %xmm18, %xmm11
    divsd   %xmm12, %xmm11
    minsd   %xmm9, %xmm11
    maxsd   %xmm8, %xmm11            # a in xmm11

    # z_part = min(1, (0.75 - Z) / 0.50)
    movsd   %xmm0, %xmm18
    subsd   %xmm18, %xmm13
    divsd   %xmm14, %xmm13
    minsd   %xmm9, %xmm13            # z_part in xmm13

    # f_{i+1} = (u[i+2] < u[i]) ? max(a, z_part) : 1
    comisd  %xmm7, %xmm6
    jb      .Ljp1_use_max
    movsd   %xmm9, %xmm16
    jmp     .Ljp1_done
.Ljp1_use_max:
    maxsd   %xmm13, %xmm11
    movsd   %xmm11, %xmm16
.Ljp1_done:
    movsd   %xmm16, 32(%rsp)         # save f_{i+1}

    # flat[i] = min(f_{i-1}, f_i, f_{i+1})
    movsd   16(%rsp), %xmm16         # f_{i-1}
    movsd   24(%rsp), %xmm17
    minsd   %xmm17, %xmm16           # min(f_{i-1}, f_i)
    movsd   32(%rsp), %xmm17
    minsd   %xmm17, %xmm16           # min(..., f_{i+1})

    movsd   %xmm16, (%r12,%rbx,8)    # flat[i] = xmm16

    # Next iteration
    addq    $1, %rbx
    cmpq    %r14, %rbx
    jl      .Lloop

.Ldone:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size spark_flattening, .-spark_flattening
