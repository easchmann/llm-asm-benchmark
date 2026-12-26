# spark_flattening - x86-64 assembly implementation
# System V calling convention:
#   %rdi = n (long)
#   %rsi = q (const double *)
#   %rdx = flat (double *)

    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Arguments
    # %rdi = n
    # %rsi = q
    # %rdx = flat

    # Save arguments
    movq    %rdi, %r8      # r8 = n
    movq    %rsi, %r12     # r12 = q
    movq    %rdx, %r13     # r13 = flat

    # Constants
    movsd   $1e-99, %xmm0
    movsd   $0.85, %xmm1
    movsd   $0.75, %xmm2
    movsd   $0.25, %xmm3
    # 0.85 - 0.75 = 0.10
    # 0.75 - 0.25 = 0.50

    movsd   $0.10, %xmm4   # denominator for (0.85 - beta) / 0.10
    movsd   $0.50, %xmm5   # denominator for (0.75 - z) / 0.50
    movsd   $1.0, %xmm6    # for clamping
    movsd   $0.0, %xmm7    # for clamping

    # Loop: for i = 0 to n-1
    movq    $0, %rcx        # i = 0

    # Check if n == 0 (shouldn't happen but just in case)
    cmpq    $0, %r8
    je      .Ldone

.Lloop:
    # i is in %rcx
    # For each j in {i-1, i, i+1}:
    #   j_val = value computed from pressures and x-velocities

    # We'll compute the three values and take the minimum.

    # Helper: compute value for a given j
    # The value for j depends on:
    #   d1 = |P[j+1] - P[j-1]|
    #   d2 = |P[j+2] - P[j-2]| (floor at 1e-99)
    #   beta = d1 / d2
    #   z = d1 / (gamma[j] * P[j])
    #   if U[j+1] < U[j-1]:
    #       val1 = clamp((0.85 - beta) / 0.10, 0, 1)
    #       val2 = min((0.75 - z) / 0.50, 1)  # capped at 1
    #       val = max(val1, val2)
    #   else:
    #       val = 1

    # Let's compute for j = i-1 first, then j = i, then j = i+1

    # For a given j, cell index in q is j+3, so offset is 7*(j+3)*8 bytes
    # pressure is at offset 4 within the cell (0-indexed: density=0, xu=1, yu=2, zu=3, P=4, gamma=5, e=6)
    # So pressure of cell j is at q + 7*(j+3)*8 + 4*8
    # x-velocity of cell j is at q + 7*(j+3)*8 + 1*8

    # For j = i-1:
    #   j+1 = i, j-1 = i-2, j+2 = i+1, j-2 = i-3
    #   P[i]   = q[7*(i+3)+4]
    #   P[i-2] = q[7*(i+1)+4]
    #   P[i+1] = q[7*(i+4)+4]
    #   P[i-3] = q[7*i+4]
    #   gamma[i-1] = q[7*(i+2)+5]
    #   P[i-1] = q[7*(i+2)+4]
    #   U[i]    = q[7*(i+3)+1]
    #   U[i-2] = q[7*(i+1)+1]

    # Let me define a sub-routine-like approach. Since we can't easily use macros in inline asm,
    # I'll compute each of the three values separately.

    # Actually, let me just inline the computation for each j.

    # Compute value for j = i-1
    # d1 = |P[i] - P[i-2]|
    # d2 = |P[i+1] - P[i-3]| (floor 1e-99)
    # beta = d1 / max(d2, 1e-99)
    # z = d1 / (gamma[i-1] * P[i-1])
    # if U[i] < U[i-2]:
    #   val = max(clamp((0.85-beta)/0.10, 0, 1), min((0.75-z)/0.50, 1))
    # else:
    #   val = 1

    # Let me use registers more carefully. I'll compute all three values and keep track of the minimum.

    # I'll use a helper approach: compute value for j, store in %xmm8 (tentative), and track min in %xmm9.

    # Initialize min to 1.0 (the maximum possible value)
    movsd   $1.0, %xmm9    # current minimum, start at 1.0

    # --- Compute for j = i-1 ---
    # P[i]   at q + 7*(i+3)*8 + 4*8 = q + (7i+21+4)*8 = q + (7i+25)*8
    # P[i-2] at q + 7*(i+1)*8 + 4*8 = q + (7i+7+4)*8 = q + (7i+11)*8
    # P[i+1] at q + 7*(i+4)*8 + 4*8 = q + (7i+28+4)*8 = q + (7i+32)*8
    # P[i-3] at q + 7*i*8 + 4*8 = q + (7i+4)*8
    # gamma[i-1] at q + 7*(i+2)*8 + 5*8 = q + (7i+14+5)*8 = q + (7i+19)*8
    # P[i-1] at q + 7*(i+2)*8 + 4*8 = q + (7i+14+4)*8 = q + (7i+18)*8
    # U[i]    at q + 7*(i+3)*8 + 1*8 = q + (7i+21+1)*8 = q + (7i+22)*8
    # U[i-2] at q + 7*(i+1)*8 + 1*8 = q + (7i+7+1)*8 = q + (7i+8)*8

    # Compute 7*i*8 = 56*i
    movq    %rcx, %r10
    leaq    (%r12, %r10, 56), %r11   # r11 = q + 56*i = base for cell i (7 doubles per cell, so 56 bytes)

    # P[i] = *(r11 + 25*8) = *(r11 + 200)
    # P[i-2] = *(r11 + 11*8) = *(r11 + 88)
    # P[i+1] = *(r11 + 32*8) = *(r11 + 256)
    # P[i-3] = *(r11 + 4*8) = *(r11 + 32)
    # gamma[i-1] = *(r11 + 19*8) = *(r11 + 152)
    # P[i-1] = *(r11 + 18*8) = *(r11 + 144)
    # U[i] = *(r11 + 22*8) = *(r11 + 176)
    # U[i-2] = *(r11 + 8*8) = *(r11 + 64)

    # d1 = |P[i] - P[i-2]|
    movsd   200(%r11), %xmm0
    movsd   88(%r11), %xmm1
    subsd   %xmm1, %xmm0       # xmm0 = P[i] - P[i-2]
    # abs
    orpd    %xmm7, %xmm0       # hmm, that's not right for abs. Use AND with sign mask or use ucomisd.
    # Actually, let me use a proper abs: load sign mask
    # Better: use a subroutine or just compute carefully.
    # For double abs: AND with 0x7FFFFFFF7FFFFFFF
    # Let me use a different approach: if negative, negate.

    # I'll write a small inline abs using comparisons.
    # Actually, let me precompute the sign mask.
    # movq $0x7FFFFFFFFFFFFFFF, ... then andpd.

    # Let me redo this with a cleaner approach. I'll load the values and compute abs using:
    #   if val < 0, val = -val

    # Let me start over with a cleaner register strategy.

    # For each j, I need:
    #   P_a = P[j+1]
    #   P_b = P[j-1]
    #   d1 = |P_a - P_b|
    #   P_c = P[j+2]
    #   P_d = P[j-2]
    #   d2 = |P_c - P_d|
    #   if d2 < 1e-99: d2 = 1e-99
    #   beta = d1 / d2
    #   gam = gamma[j]
    #   P_j = P[j]
    #   z = d1 / (gam * P_j)
    #   U_a = U[j+1]
    #   U_b = U[j-1]
    #   if U_a < U_b:
    #     val1 = (0.85 - beta) / 0.10
    #     clamp val1 to [0,1]
    #     val2 = (0.75 - z) / 0.50
    #     cap val2 at 1
    #     val = max(val1, val2)
    #   else:
    #     val = 1

    # This is getting complex. Let me just write it step by step for each j.

    # I'll use a helper macro-like approach by just writing the code three times.

    # Let me restart with a cleaner plan. I'll use a loop over the three j values using a small inner loop
    # or just unroll.

    # Given the complexity, let me just carefully compute each of the three values.

    # I'll use these registers:
    # %xmm0-%xmm3: working
    # %xmm4: 0.10
    # %xmm5: 0.50
    # %xmm6: 1.0
    # %xmm7: 0.0
    # %xmm8: current value for this j
    # %xmm9: running minimum (starts at 1.0)

    # Reset constants since they got clobbered
    movsd   $0.10, %xmm4
    movsd   $0.50, %xmm5
    movsd   $1.0, %xmm6
    movsd   $0.0, %xmm7
    movsd   $1e-99, %xmm0   # 1e-99 constant
    # Save 1e-99 in a memory location or use %xmm15 or similar
    # Actually let me use a stack slot or just reload each time.

    # I'll store 1e-99, 0.85, 0.75, 0.25, 0.10, 0.50, 1.0, 0.0 in stack or use immediates.
    # For simplicity, I'll reload constants as needed.

    # --- j = i-1 ---
    # Using r11 = q + 56*i
    # P[i]   at r11+200
    # P[i-2] at r11+88
    # P[i+1] at r11+256
    # P[i-3] at r11+32
    # gamma[i-1] at r11+152
    # P[i-1] at r11+144
    # U[i]    at r11+176
    # U[i-2] at r11+64

    # d1 = |P[i] - P[i-2]|
    movsd   200(%r11), %xmm0
    movsd   88(%r11), %xmm1
    subsd   %xmm1, %xmm0
    # abs xmm0
    ucomisd %xmm7, %xmm0
    jb      .Labs0
    jmp     .Lnoabs0
.Labs0:
    negsd   %xmm0, %xmm0
.Lnoabs0:

    # d2 = |P[i+1] - P[i-3]|
    movsd   256(%r11), %xmm1
    movsd   32(%r11), %xmm2
    subsd   %xmm2, %xmm1
    # abs xmm1
    ucomisd %xmm7, %xmm1
    jb      .Labs1
    jmp     .Lnoabs1
.Labs1:
    negsd   %xmm1, %xmm1
.Lnoabs1:

    # floor d2 at 1e-99
    movsd   $1e-99, %xmm3
    ucomisd %xmm3, %xmm1
    jbe     .Lfloord2_1
    jmp     .LnoFloord2_1
.Lfloord2_1:
    movsd   %xmm3, %xmm1
.LnoFloord2_1:

    # beta = d1 / d2
    divsd   %xmm1, %xmm0     # xmm0 = d1/d2 = beta

    # gam = gamma[i-1], P_j = P[i-1]
    movsd   152(%r11), %xmm1
    movsd   144(%r11), %xmm2
    mulsd   %xmm2, %xmm1     # xmm1 = gamma[i-1] * P[i-1]

    # z = d1 / (gamma[i-1] * P[i-1])
    # d1 is... we overwrote xmm0 with beta. Need to recompute or save d1.
    # Oops, let me save d1 before computing beta.

    # Let me redo this more carefully with saved values.

    # Actually, let me just reload d1.
    # d1 = |P[i] - P[i-2]|
    movsd   200(%r11), %xmm3
    movsd   88(%r11), %xmm0
    subsd   %xmm0, %xmm3
    ucomisd %xmm7, %xmm3
    jb      .Labs0b
    jmp     .Lnoabs0b
.Labs0b:
    negsd   %xmm3, %xmm3
.Lnoabs0b:

    # Now xmm3 = d1, xmm0 = beta (from before)
    # z = d1 / (gamma[i-1] * P[i-1]) = xmm3 / xmm1
    divsd   %xmm1, %xmm3     # xmm3 = z

    # U_a = U[i], U_b = U[i-2]
    movsd   176(%r11), %xmm1
    movsd   64(%r11), %xmm2
    ucomisd %xmm2, %xmm1     # compare U[i] and U[i-2]
    ja      .Lelse1           # if U[i] >= U[i-2], val = 1

    # U[i] < U[i-2], so compute val
    # val1 = (0.85 - beta) / 0.10
    movsd   $0.85, %xmm1
    subsd   %xmm0, %xmm1     # xmm1 = 0.85 - beta
    movsd   $0.10, %xmm2
    divsd   %xmm2, %xmm1     # xmm1 = (0.85 - beta) / 0.10

    # clamp to [0, 1]
    # if xmm1 < 0, xmm1 = 0
    ucomisd %xmm7, %xmm1
    jb      .Lclamp0_1
    jmp     .LnoClamp0_1
.Lclamp0_1:
    movsd   %xmm7, %xmm1
.LnoClamp0_1:
    # if xmm1 > 1, xmm1 = 1
    movsd   $1.0, %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lclamp1_1
    jmp     .LnoClamp1_1
.Lclamp1_1:
    movsd   %xmm2, %xmm1
.LnoClamp1_1:

    # val2 = (0.75 - z) / 0.50
    movsd   $0.75, %xmm0
    subsd   %xmm3, %xmm0     # xmm0 = 0.75 - z
    movsd   $0.50, %xmm2
    divsd   %xmm2, %xmm0     # xmm0 = (0.75 - z) / 0.50

    # cap at 1 (if > 1, set to 1; if < 0, leave as is? The problem says "capped at 1" so only upper bound)
    movsd   $1.0, %xmm2
    ucomisd %xmm2, %xmm0
    jbe     .LnoCap2_1
    movsd   %xmm2, %xmm0
.LnoCap2_1:

    # val = max(val1, val2) = max(xmm1, xmm0)
    maxsd   %xmm0, %xmm1     # xmm1 = max(val1, val2)

    # xmm1 = value for j = i-1
    jmp     .Lupdate_min_1

.Lelse1:
    # val = 1
    movsd   $1.0, %xmm1

.Lupdate_min_1:
    # Update running minimum: xmm9 = min(xmm9, xmm1)
    minsd   %xmm1, %xmm9     # xmm9 = min(current min, new value)

    # --- j = i ---
    # j = i
    # j+1 = i+1, j-1 = i-1, j+2 = i+2, j-2 = i-2
    # P[i+1]   at q + 7*(i+4)*8 + 4*8 = q + (7i+28+4)*8 = q + (7i+32)*8 = r11 + 256
    # P[i-1]   at q + 7*(i+2)*8 + 4*8 = q + (7i+14+4)*8 = q + (7i+18)*8 = r11 + 144
    # P[i+2]   at q + 7*(i+5)*8 + 4*8 = q + (7i+35+4)*8 = q + (7i+39)*8 = r11 + 312
    # P[i-2]   at q + 7*(i+1)*8 + 4*8 = q + (7i+7+4)*8 = q + (7i+11)*8 = r11 + 88
    # gamma[i] at q + 7*(i+3)*8 + 5*8 = q + (7i+21+5)*8 = q + (7i+26)*8 = r11 + 208
    # P[i]     at q + 7*(i+3)*8 + 4*8 = q + (7i+21+4)*8 = q + (7i+25)*8 = r11 + 200
    # U[i+1]   at q + 7*(i+4)*8 + 1*8 = q + (7i+28+1)*8 = q + (7i+29)*8 = r11 + 232
    # U[i-1]   at q + 7*(i+2)*8 + 1*8 = q + (7i+14+1)*8 = q + (7i+15)*8 = r11 + 120

    # d1 = |P[i+1] - P[i-1]|
    movsd   256(%r11), %xmm0
    movsd   144(%r11), %xmm1
    subsd   %xmm1, %xmm0
    ucomisd %xmm7, %xmm0
    jb      .Labs0c
    jmp     .Lnoabs0c
.Labs0c:
    negsd   %xmm0, %xmm0
.Lnoabs0c:
    # xmm0 = d1

    # d2 = |P[i+2] - P[i-2]|
    movsd   312(%r11), %xmm1
    movsd   88(%r11), %xmm2
    subsd   %xmm2, %xmm1
    ucomisd %xmm7, %xmm1
    jb      .Labs1c
    jmp     .Lnoabs1c
.Labs1c:
    negsd   %xmm1, %xmm1
.Lnoabs1c:

    # floor d2 at 1e-99
    movsd   $1e-99, %xmm3
    ucomisd %xmm3, %xmm1
    jbe     .Lfloord2_2
    jmp     .LnoFloord2_2
.Lfloord2_2:
    movsd   %xmm3, %xmm1
.LnoFloord2_2:

    # beta = d1 / d2
    movsd   %xmm0, %xmm3    # save d1 in xmm3
    divsd   %xmm1, %xmm0     # xmm0 = beta

    # gam = gamma[i], P_j = P[i]
    movsd   208(%r11), %xmm1
    movsd   200(%r11), %xmm2
    mulsd   %xmm2, %xmm1     # xmm1 = gamma[i] * P[i]

    # z = d1 / (gamma[i] * P[i])
    divsd   %xmm1, %xmm3     # xmm3 = z

    # U_a = U[i+1], U_b = U[i-1]
    movsd   232(%r11), %xmm1
    movsd   120(%r11), %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lelse2

    # U[i+1] < U[i-1]
    # val1 = (0.85 - beta) / 0.10
    movsd   $0.85, %xmm1
    subsd   %xmm0, %xmm1
    movsd   $0.10, %xmm2
    divsd   %xmm2, %xmm1

    # clamp to [0,1]
    ucomisd %xmm7, %xmm1
    jb      .Lclamp0_2
    jmp     .LnoClamp0_2
.Lclamp0_2:
    movsd   %xmm7, %xmm1
.LnoClamp0_2:
    movsd   $1.0, %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lclamp1_2
    jmp     .LnoClamp1_2
.Lclamp1_2:
    movsd   %xmm2, %xmm1
.LnoClamp1_2:

    # val2 = (0.75 - z) / 0.50
    movsd   $0.75, %xmm0
    subsd   %xmm3, %xmm0
    movsd   $0.50, %xmm2
    divsd   %xmm2, %xmm0

    # cap at 1
    movsd   $1.0, %xmm2
    ucomisd %xmm2, %xmm0
    jbe     .LnoCap2_2
    movsd   %xmm2, %xmm0
.LnoCap2_2:

    # val = max(val1, val2)
    maxsd   %xmm0, %xmm1
    jmp     .Lupdate_min_2

.Lelse2:
    movsd   $1.0, %xmm1

.Lupdate_min_2:
    minsd   %xmm1, %xmm9

    # --- j = i+1 ---
    # j = i+1
    # j+1 = i+2, j-1 = i, j+2 = i+3, j-2 = i+1
    # P[i+2]   at q + 7*(i+5)*8 + 4*8 = r11 + 312
    # P[i]     at q + 7*(i+3)*8 + 4*8 = r11 + 200
    # P[i+3]   at q + 7*(i+6)*8 + 4*8 = q + (7i+42+4)*8 = q + (7i+46)*8 = r11 + 368
    # P[i+1]   at q + 7*(i+4)*8 + 4*8 = r11 + 256
    # gamma[i+1] at q + 7*(i+4)*8 + 5*8 = q + (7i+28+5)*8 = q + (7i+33)*8 = r11 + 264
    # P[i+1]   at r11 + 256
    # U[i+2]   at q + 7*(i+5)*8 + 1*8 = q + (7i+35+1)*8 = q + (7i+36)*8 = r11 + 288
    # U[i]     at q + 7*(i+3)*8 + 1*8 = q + (7i+21+1)*8 = q + (7i+22)*8 = r11 + 176

    # d1 = |P[i+2] - P[i]|
    movsd   312(%r11), %xmm0
    movsd   200(%r11), %xmm1
    subsd   %xmm1, %xmm0
    ucomisd %xmm7, %xmm0
    jb      .Labs0d
    jmp     .Lnoabs0d
.Labs0d:
    negsd   %xmm0, %xmm0
.Lnoabs0d:
    # xmm0 = d1

    # d2 = |P[i+3] - P[i+1]|
    movsd   368(%r11), %xmm1
    movsd   256(%r11), %xmm2
    subsd   %xmm2, %xmm1
    ucomisd %xmm7, %xmm1
    jb      .Labs1d
    jmp     .Lnoabs1d
.Labs1d:
    negsd   %xmm1, %xmm1
.Lnoabs1d:

    # floor d2 at 1e-99
    movsd   $1e-99, %xmm3
    ucomisd %xmm3, %xmm1
    jbe     .Lfloord2_3
    jmp     .LnoFloord2_3
.Lfloord2_3:
    movsd   %xmm3, %xmm1
.LnoFloord2_3:

    # beta = d1 / d2
    movsd   %xmm0, %xmm3    # save d1
    divsd   %xmm1, %xmm0     # xmm0 = beta

    # gam = gamma[i+1], P_j = P[i+1]
    movsd   264(%r11), %xmm1
    movsd   256(%r11), %xmm2
    mulsd   %xmm2, %xmm1     # xmm1 = gamma[i+1] * P[i+1]

    # z = d1 / (gamma[i+1] * P[i+1])
    divsd   %xmm1, %xmm3     # xmm3 = z

    # U_a = U[i+2], U_b = U[i]
    movsd   288(%r11), %xmm1
    movsd   176(%r11), %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lelse3

    # U[i+2] < U[i]
    # val1 = (0.85 - beta) / 0.10
    movsd   $0.85, %xmm1
    subsd   %xmm0, %xmm1
    movsd   $0.10, %xmm2
    divsd   %xmm2, %xmm1

    # clamp to [0,1]
    ucomisd %xmm7, %xmm1
    jb      .Lclamp0_3
    jmp     .LnoClamp0_3
.Lclamp0_3:
    movsd   %xmm7, %xmm1
.LnoClamp0_3:
    movsd   $1.0, %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lclamp1_3
    jmp     .LnoClamp1_3
.Lclamp1_3:
    movsd   %xmm2, %xmm1
.LnoClamp1_3:

    # val2 = (0.75 - z) / 0.50
    movsd   $0.75, %xmm0
    subsd   %xmm3, %xmm0
    movsd   $0.50, %xmm2
    divsd   %xmm2, %xmm0

    # cap at 1
    movsd   $1.0, %xmm2
    ucomisd %xmm2, %xmm0
    jbe     .LnoCap2_3
    movsd   %xmm2, %xmm0
.LnoCap2_3:

    # val = max(val1, val2)
    maxsd   %xmm0, %xmm1
    jmp     .Lupdate_min_3

.Lelse3:
    movsd   $1.0, %xmm1

.Lupdate_min_3:
    minsd   %xmm1, %xmm9

    # Store flat[i] = xmm9
    movsd   %xmm9, (%r13, %rcx, 8)

    # i++
    addq    $1, %rcx
    cmpq    %rcx, %r8
    jb      .Lloop

.Ldone:
    # Restore registers
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size spark_flattening, .-spark_flattening
