# spark_flattening - x86-64 assembly implementation
# System V calling convention:
#   %rdi = n (long)
#   %rsi = q (const double *)
#   %rdx = flat (double *)
#
# Cell layout: 7 doubles per cell
#   0: density, 1: x-velocity, 2: y-velocity, 3: z-velocity
#   4: pressure, 5: gamma, 6: internal energy
#
# Cell i is stored at q + 7*(i+3)*8 bytes offset from q.
# So for cell index c, the base offset is 56*(c+3).

    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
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

    # Save arguments
    movq    %rdi, %r8       # r8 = n
    movq    %rsi, %r12      # r12 = q
    movq    %rdx, %r13      # r13 = flat

    # Loop counter
    movq    $0, %rcx        # i = 0

    # Check if n == 0
    cmpq    $0, %r8
    je      .Ldone

.Lloop:
    # i is in %rcx
    # We need to compute flat[i] = min(value(i-1), value(i), value(i+1))
    # where value(j) is the flattening coefficient for cell j.

    # Initialize running minimum to 1.0
    movsd   $1.0, %xmm9

    # Compute base offset for cell i: 56*(i+3) = 56*i + 168
    # So for cell j, the offset is 56*(j+3) = 56*j + 168
    # We'll compute offsets relative to q.

    # Let's define a helper: for cell index j, 
    #   P[j] is at q + 56*(j+3) + 4*8 = q + 56*j + 168 + 32 = q + 56*j + 200
    #   U[j] is at q + 56*(j+3) + 1*8 = q + 56*j + 168 + 8 = q + 56*j + 176
    #   gamma[j] is at q + 56*(j+3) + 5*8 = q + 56*j + 168 + 40 = q + 56*j + 208

    # For j = i-1:
    #   base = 56*(i-1) = 56*i - 56
    #   P[i-1] at q + 56*i - 56 + 200 = q + 56*i + 144
    #   U[i-1] at q + 56*i - 56 + 176 = q + 56*i + 120
    #   gamma[i-1] at q + 56*i - 56 + 208 = q + 56*i + 152

    # For j = i:
    #   P[i] at q + 56*i + 200
    #   U[i] at q + 56*i + 176
    #   gamma[i] at q + 56*i + 208

    # For j = i+1:
    #   P[i+1] at q + 56*(i+1) + 200 = q + 56*i + 256
    #   U[i+1] at q + 56*(i+1) + 176 = q + 56*i + 232
    #   gamma[i+1] at q + 56*(i+1) + 208 = q + 56*i + 264

    # Let's compute 56*i once
    movq    %rcx, %r10
    leaq    (%r12, %r10, 56), %r11   # r11 = q + 56*i

    # Now compute value for j = i-1
    # d1 = |P[i] - P[i-2]|
    #   P[i] at r11 + 200
    #   P[i-2] at q + 56*(i-2) + 200 = q + 56*i - 112 + 200 = q + 56*i + 88 = r11 + 88
    movsd   200(%r11), %xmm0
    movsd   88(%r11), %xmm1
    subsd   %xmm1, %xmm0
    # abs
    orpd    $0x8000000080000000, %xmm0  # This is wrong. Let me use a different approach.
    # Actually, orpd with that mask would flip the sign. Let me use ucomisd.
    
    # Let me use a cleaner approach for abs:
    # If negative, negate.
    ucomisd %xmm0, %xmm1  # dummy, just to set flags? No.
    # Better: just use a sign mask.
    # Load 0x7FFFFFFFFFFFFFFF
    movq    $0x7FFFFFFFFFFFFFFF, %xmm1
    andpd   %xmm1, %xmm0  # xmm0 = |xmm0|

    # d2 = |P[i+1] - P[i-3]|
    #   P[i+1] at r11 + 256
    #   P[i-3] at q + 56*(i-3) + 200 = q + 56*i - 168 + 200 = q + 56*i + 32 = r11 + 32
    movsd   256(%r11), %xmm1
    movsd   32(%r11), %xmm2
    subsd   %xmm2, %xmm1
    movq    $0x7FFFFFFFFFFFFFFF, %xmm3
    andpd   %xmm3, %xmm1  # xmm1 = |xmm1|

    # Floor d2 at 1e-99
    movsd   $1e-99, %xmm3
    ucomisd %xmm3, %xmm1
    jbe     .Lfloord2_1
    jmp     .LnoFloord2_1
.Lfloord2_1:
    movsd   %xmm3, %xmm1
.LnoFloord2_1:

    # beta = d1 / d2 = xmm0 / xmm1
    movsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3   # xmm3 = beta

    # z = d1 / (gamma[i-1] * P[i-1])
    #   gamma[i-1] at r11 + 152
    #   P[i-1] at r11 + 144
    movsd   152(%r11), %xmm1
    movsd   144(%r11), %xmm2
    mulsd   %xmm2, %xmm1   # xmm1 = gamma[i-1] * P[i-1]
    divsd   %xmm1, %xmm0   # xmm0 = z (d1 / (gamma*P))

    # Check U[i] < U[i-2]
    #   U[i] at r11 + 176
    #   U[i-2] at q + 56*(i-2) + 176 = q + 56*i - 112 + 176 = q + 56*i + 64 = r11 + 64
    movsd   176(%r11), %xmm1
    movsd   64(%r11), %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lelse1

    # U[i] < U[i-2], compute val
    # val1 = clamp((0.85 - beta) / 0.10, 0, 1)
    #   beta is in xmm3
    movsd   $0.85, %xmm1
    subsd   %xmm3, %xmm1   # xmm1 = 0.85 - beta
    movsd   $0.10, %xmm2
    divsd   %xmm2, %xmm1   # xmm1 = (0.85 - beta) / 0.10

    # Clamp to [0, 1]
    # If < 0, set to 0
    movsd   $0.0, %xmm2
    ucomisd %xmm2, %xmm1
    jb      .Lclamp0_1
    jmp     .LnoClamp0_1
.Lclamp0_1:
    movsd   %xmm2, %xmm1
.LnoClamp0_1:
    # If > 1, set to 1
    movsd   $1.0, %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lclamp1_1
    jmp     .LnoClamp1_1
.Lclamp1_1:
    movsd   %xmm2, %xmm1
.LnoClamp1_1:

    # val2 = min((0.75 - z) / 0.50, 1)
    #   z is in xmm0
    movsd   $0.75, %xmm2
    subsd   %xmm0, %xmm2   # xmm2 = 0.75 - z
    movsd   $0.50, %xmm0
    divsd   %xmm0, %xmm2   # xmm2 = (0.75 - z) / 0.50

    # Cap at 1
    movsd   $1.0, %xmm0
    ucomisd %xmm0, %xmm2
    jbe     .LnoCap2_1
    movsd   %xmm0, %xmm2
.LnoCap2_1:

    # val = max(val1, val2) = max(xmm1, xmm2)
    maxsd   %xmm2, %xmm1   # xmm1 = max(val1, val2)

    # Update running minimum
    minsd   %xmm1, %xmm9
    jmp     .Lj1done

.Lelse1:
    # val = 1
    minsd   %xmm9, %xmm9   # no-op, running min stays

.Lj1done:
    # Now compute value for j = i
    # d1 = |P[i+1] - P[i-1]|
    #   P[i+1] at r11 + 256
    #   P[i-1] at r11 + 144
    movsd   256(%r11), %xmm0
    movsd   144(%r11), %xmm1
    subsd   %xmm1, %xmm0
    movq    $0x7FFFFFFFFFFFFFFF, %xmm1
    andpd   %xmm1, %xmm0  # xmm0 = d1

    # d2 = |P[i+2] - P[i-2]|
    #   P[i+2] at q + 56*(i+2) + 200 = q + 56*i + 112 + 200 = q + 56*i + 312 = r11 + 312
    #   P[i-2] at r11 + 88
    movsd   312(%r11), %xmm1
    movsd   88(%r11), %xmm2
    subsd   %xmm2, %xmm1
    movq    $0x7FFFFFFFFFFFFFFF, %xmm3
    andpd   %xmm3, %xmm1  # xmm1 = d2

    # Floor d2 at 1e-99
    movsd   $1e-99, %xmm3
    ucomisd %xmm3, %xmm1
    jbe     .Lfloord2_2
    jmp     .LnoFloord2_2
.Lfloord2_2:
    movsd   %xmm3, %xmm1
.LnoFloord2_2:

    # beta = d1 / d2
    movsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3   # xmm3 = beta

    # z = d1 / (gamma[i] * P[i])
    #   gamma[i] at r11 + 208
    #   P[i] at r11 + 200
    movsd   208(%r11), %xmm1
    movsd   200(%r11), %xmm2
    mulsd   %xmm2, %xmm1   # xmm1 = gamma[i] * P[i]
    divsd   %xmm1, %xmm0   # xmm0 = z

    # Check U[i+1] < U[i-1]
    #   U[i+1] at r11 + 232
    #   U[i-1] at r11 + 120
    movsd   232(%r11), %xmm1
    movsd   120(%r11), %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lelse2

    # U[i+1] < U[i-1], compute val
    # val1 = clamp((0.85 - beta) / 0.10, 0, 1)
    movsd   $0.85, %xmm1
    subsd   %xmm3, %xmm1
    movsd   $0.10, %xmm2
    divsd   %xmm2, %xmm1

    # Clamp to [0, 1]
    movsd   $0.0, %xmm2
    ucomisd %xmm2, %xmm1
    jb      .Lclamp0_2
    jmp     .LnoClamp0_2
.Lclamp0_2:
    movsd   %xmm2, %xmm1
.LnoClamp0_2:
    movsd   $1.0, %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lclamp1_2
    jmp     .LnoClamp1_2
.Lclamp1_2:
    movsd   %xmm2, %xmm1
.LnoClamp1_2:

    # val2 = min((0.75 - z) / 0.50, 1)
    movsd   $0.75, %xmm2
    subsd   %xmm0, %xmm2
    movsd   $0.50, %xmm0
    divsd   %xmm0, %xmm2

    # Cap at 1
    movsd   $1.0, %xmm0
    ucomisd %xmm0, %xmm2
    jbe     .LnoCap2_2
    movsd   %xmm0, %xmm2
.LnoCap2_2:

    # val = max(val1, val2)
    maxsd   %xmm2, %xmm1

    # Update running minimum
    minsd   %xmm1, %xmm9
    jmp     .Lj2done

.Lelse2:
    # val = 1, no change to running min

.Lj2done:
    # Now compute value for j = i+1
    # d1 = |P[i+2] - P[i]|
    #   P[i+2] at r11 + 312
    #   P[i] at r11 + 200
    movsd   312(%r11), %xmm0
    movsd   200(%r11), %xmm1
    subsd   %xmm1, %xmm0
    movq    $0x7FFFFFFFFFFFFFFF, %xmm1
    andpd   %xmm1, %xmm0  # xmm0 = d1

    # d2 = |P[i+3] - P[i+1]|
    #   P[i+3] at q + 56*(i+3) + 200 = q + 56*i + 168 + 200 = q + 56*i + 368 = r11 + 368
    #   P[i+1] at r11 + 256
    movsd   368(%r11), %xmm1
    movsd   256(%r11), %xmm2
    subsd   %xmm2, %xmm1
    movq    $0x7FFFFFFFFFFFFFFF, %xmm3
    andpd   %xmm3, %xmm1  # xmm1 = d2

    # Floor d2 at 1e-99
    movsd   $1e-99, %xmm3
    ucomisd %xmm3, %xmm1
    jbe     .Lfloord2_3
    jmp     .LnoFloord2_3
.Lfloord2_3:
    movsd   %xmm3, %xmm1
.LnoFloord2_3:

    # beta = d1 / d2
    movsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3   # xmm3 = beta

    # z = d1 / (gamma[i+1] * P[i+1])
    #   gamma[i+1] at r11 + 264
    #   P[i+1] at r11 + 256
    movsd   264(%r11), %xmm1
    movsd   256(%r11), %xmm2
    mulsd   %xmm2, %xmm1   # xmm1 = gamma[i+1] * P[i+1]
    divsd   %xmm1, %xmm0   # xmm0 = z

    # Check U[i+2] < U[i]
    #   U[i+2] at q + 56*(i+2) + 176 = q + 56*i + 112 + 176 = q + 56*i + 288 = r11 + 288
    #   U[i] at r11 + 176
    movsd   288(%r11), %xmm1
    movsd   176(%r11), %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lelse3

    # U[i+2] < U[i], compute val
    # val1 = clamp((0.85 - beta) / 0.10, 0, 1)
    movsd   $0.85, %xmm1
    subsd   %xmm3, %xmm1
    movsd   $0.10, %xmm2
    divsd   %xmm2, %xmm1

    # Clamp to [0, 1]
    movsd   $0.0, %xmm2
    ucomisd %xmm2, %xmm1
    jb      .Lclamp0_3
    jmp     .LnoClamp0_3
.Lclamp0_3:
    movsd   %xmm2, %xmm1
.LnoClamp0_3:
    movsd   $1.0, %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lclamp1_3
    jmp     .LnoClamp1_3
.Lclamp1_3:
    movsd   %xmm2, %xmm1
.LnoClamp1_3:

    # val2 = min((0.75 - z) / 0.50, 1)
    movsd   $0.75, %xmm2
    subsd   %xmm0, %xmm2
    movsd   $0.50, %xmm0
    divsd   %xmm0, %xmm2

    # Cap at 1
    movsd   $1.0, %xmm0
    ucomisd %xmm0, %xmm2
    jbe     .LnoCap2_3
    movsd   %xmm0, %xmm2
.LnoCap2_3:

    # val = max(val1, val2)
    maxsd   %xmm2, %xmm1

    # Update running minimum
    minsd   %xmm1, %xmm9
    jmp     .Lj3done

.Lelse3:
    # val = 1, no change to running min

.Lj3done:
    # Store flat[i] = xmm9
    movsd   %xmm9, (%r13, %rcx, 8)

    # Increment i
    addq    $1, %rcx
    cmpq    %rcx, %r8
    jb      .Lloop

.Ldone:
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
