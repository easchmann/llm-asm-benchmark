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

# Constants
    .section .rodata
.LC0:
    .quad 1.0
.LC1:
    .quad 1e-99
.LC2:
    .quad 0.85
.LC3:
    .quad 0.10
.LC4:
    .quad 0.0
.LC5:
    .quad 0.75
.LC6:
    .quad 0.50
.LC7:
    .quad 0x7FFFFFFFFFFFFFFF

    .text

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
    movsd   .LC0(%rip), %xmm9

    # Compute base offset for cell i: 56*(i+3) = 56*i + 168
    # We'll compute offsets relative to q.
    # For cell index j, the base offset is 56*(j+3) = 56*j + 168
    # Let's compute 56*i once
    movq    %rcx, %r10
    shlq    $6, %r10          # 64*i
    leaq    (%r10, %r10, 7), %r10  # 7*64*i = 448*i ... no
    # Actually 56*i: let's compute differently
    # 56 = 64 - 8
    # Or use mul: imulq $56, %rcx, %r10
    imulq   $56, %rcx, %r10   # r10 = 56*i
    leaq    (%r12, %r10), %r11   # r11 = q + 56*i

    # Now compute value for j = i-1
    # For cell j = i-1:
    #   d = |P[j+1] - P[j-1]| = |P[i] - P[i-2]|
    #   P[i] at q + 56*(i+3) + 32 = q + 56*i + 168 + 32 = q + 56*i + 200 = r11 + 200
    #   P[i-2] at q + 56*(i-2+3) + 32 = q + 56*(i+1) + 32 = q + 56*i + 56 + 32 = q + 56*i + 88 = r11 + 88
    movsd   200(%r11), %xmm0
    movsd   88(%r11), %xmm1
    subsd   %xmm1, %xmm0
    # abs
    movq    .LC7(%rip), %xmm1
    andpd   %xmm1, %xmm0  # xmm0 = |xmm0|

    #   d2 = |P[j+2] - P[j-2]| = |P[i+1] - P[i-3]|
    #   P[i+1] at q + 56*(i+1+3) + 32 = q + 56*(i+4) + 32 = q + 56*i + 224 + 32 = q + 56*i + 256 = r11 + 256
    #   P[i-3] at q + 56*(i-3+3) + 32 = q + 56*i + 32 = r11 + 32
    movsd   256(%r11), %xmm1
    movsd   32(%r11), %xmm2
    subsd   %xmm2, %xmm1
    movq    .LC7(%rip), %xmm3
    andpd   %xmm3, %xmm1  # xmm1 = |xmm1|

    # Floor d2 at 1e-99
    movsd   .LC1(%rip), %xmm3
    ucomisd %xmm3, %xmm1
    jbe     .Lfloord2_1
    jmp     .LnoFloord2_1
.Lfloord2_1:
    movsd   %xmm3, %xmm1
.LnoFloord2_1:

    # beta = d1 / d2 = xmm0 / xmm1
    movsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3   # xmm3 = beta

    # z = d1 / (gamma[j] * P[j]) = d1 / (gamma[i-1] * P[i-1])
    #   gamma[i-1] at q + 56*(i-1+3) + 40 = q + 56*(i+2) + 40 = q + 56*i + 112 + 40 = q + 56*i + 152 = r11 + 152
    #   P[i-1] at q + 56*(i-1+3) + 32 = q + 56*(i+2) + 32 = q + 56*i + 112 + 32 = q + 56*i + 144 = r11 + 144
    movsd   152(%r11), %xmm1
    movsd   144(%r11), %xmm2
    mulsd   %xmm2, %xmm1   # xmm1 = gamma[i-1] * P[i-1]
    divsd   %xmm1, %xmm0   # xmm0 = z (d1 / (gamma*P))

    # Check U[j+1] < U[j-1], i.e., U[i] < U[i-2]
    #   U[i] at q + 56*(i+3) + 8 = q + 56*i + 168 + 8 = q + 56*i + 176 = r11 + 176
    #   U[i-2] at q + 56*(i-2+3) + 8 = q + 56*(i+1) + 8 = q + 56*i + 56 + 8 = q + 56*i + 64 = r11 + 64
    movsd   176(%r11), %xmm1
    movsd   64(%r11), %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lelse1

    # U[i] < U[i-2], compute val
    # val1 = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1) = clamp((0.85 - beta) / 0.10, 0, 1)
    #   beta is in xmm3
    movsd   .LC2(%rip), %xmm1
    subsd   %xmm3, %xmm1   # xmm1 = 0.85 - beta
    movsd   .LC3(%rip), %xmm2
    divsd   %xmm2, %xmm1   # xmm1 = (0.85 - beta) / 0.10

    # Clamp to [0, 1]
    # If < 0, set to 0
    movsd   .LC4(%rip), %xmm2
    ucomisd %xmm2, %xmm1
    jb      .Lclamp0_1
    jmp     .LnoClamp0_1
.Lclamp0_1:
    movsd   %xmm2, %xmm1
.LnoClamp0_1:
    # If > 1, set to 1
    movsd   .LC0(%rip), %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lclamp1_1
    jmp     .LnoClamp1_1
.Lclamp1_1:
    movsd   %xmm2, %xmm1
.LnoClamp1_1:

    # val2 = (0.75 - z) / (0.75 - 0.25) = (0.75 - z) / 0.50, capped at 1
    #   z is in xmm0
    movsd   .LC5(%rip), %xmm2
    subsd   %xmm0, %xmm2   # xmm2 = 0.75 - z
    movsd   .LC6(%rip), %xmm0
    divsd   %xmm0, %xmm2   # xmm2 = (0.75 - z) / 0.50

    # Cap at 1
    movsd   .LC0(%rip), %xmm0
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
    # running min stays the same

.Lj1done:
    # Now compute value for j = i
    # d1 = |P[i+1] - P[i-1]|
    #   P[i+1] at r11 + 256
    #   P[i-1] at r11 + 144
    movsd   256(%r11), %xmm0
    movsd   144(%r11), %xmm1
    subsd   %xmm1, %xmm0
    movq    .LC7(%rip), %xmm1
    andpd   %xmm1, %xmm0  # xmm0 = d1

    # d2 = |P[i+2] - P[i-2]|
    #   P[i+2] at q + 56*(i+2+3) + 32 = q + 56*(i+5) + 32 = q + 56*i + 280 + 32 = q + 56*i + 312 = r11 + 312
    #   P[i-2] at r11 + 88
    movsd   312(%r11), %xmm1
    movsd   88(%r11), %xmm2
    subsd   %xmm2, %xmm1
    movq    .LC7(%rip), %xmm3
    andpd   %xmm3, %xmm1  # xmm1 = d2

    # Floor d2 at 1e-99
    movsd   .LC1(%rip), %xmm3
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
    #   gamma[i] at q + 56*(i+3) + 40 = q + 56*i + 168 + 40 = q + 56*i + 208 = r11 + 208
    #   P[i] at r11 + 200
    movsd   208(%r11), %xmm1
    movsd   200(%r11), %xmm2
    mulsd   %xmm2, %xmm1   # xmm1 = gamma[i] * P[i]
    divsd   %xmm1, %xmm0   # xmm0 = z

    # Check U[i+1] < U[i-1]
    #   U[i+1] at q + 56*(i+1+3) + 8 = q + 56*(i+4) + 8 = q + 56*i + 224 + 8 = q + 56*i + 232 = r11 + 232
    #   U[i-1] at q + 56*(i-1+3) + 8 = q + 56*(i+2) + 8 = q + 56*i + 112 + 8 = q + 56*i + 120 = r11 + 120
    movsd   232(%r11), %xmm1
    movsd   120(%r11), %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lelse2

    # U[i+1] < U[i-1], compute val
    # val1 = clamp((0.85 - beta) / 0.10, 0, 1)
    movsd   .LC2(%rip), %xmm1
    subsd   %xmm3, %xmm1
    movsd   .LC3(%rip), %xmm2
    divsd   %xmm2, %xmm1

    # Clamp to [0, 1]
    movsd   .LC4(%rip), %xmm2
    ucomisd %xmm2, %xmm1
    jb      .Lclamp0_2
    jmp     .LnoClamp0_2
.Lclamp0_2:
    movsd   %xmm2, %xmm1
.LnoClamp0_2:
    movsd   .LC0(%rip), %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lclamp1_2
    jmp     .LnoClamp1_2
.Lclamp1_2:
    movsd   %xmm2, %xmm1
.LnoClamp1_2:

    # val2 = min((0.75 - z) / 0.50, 1)
    movsd   .LC5(%rip), %xmm2
    subsd   %xmm0, %xmm2
    movsd   .LC6(%rip), %xmm0
    divsd   %xmm0, %xmm2

    # Cap at 1
    movsd   .LC0(%rip), %xmm0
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
    movq    .LC7(%rip), %xmm1
    andpd   %xmm1, %xmm0  # xmm0 = d1

    # d2 = |P[i+3] - P[i+1]|
    #   P[i+3] at q + 56*(i+3+3) + 32 = q + 56*(i+6) + 32 = q + 56*i + 336 + 32 = q + 56*i + 368 = r11 + 368
    #   P[i+1] at r11 + 256
    movsd   368(%r11), %xmm1
    movsd   256(%r11), %xmm2
    subsd   %xmm2, %xmm1
    movq    .LC7(%rip), %xmm3
    andpd   %xmm3, %xmm1  # xmm1 = d2

    # Floor d2 at 1e-99
    movsd   .LC1(%rip), %xmm3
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
    #   gamma[i+1] at q + 56*(i+1+3) + 40 = q + 56*(i+4) + 40 = q + 56*i + 224 + 40 = q + 56*i + 264 = r11 + 264
    #   P[i+1] at r11 + 256
    movsd   264(%r11), %xmm1
    movsd   256(%r11), %xmm2
    mulsd   %xmm2, %xmm1   # xmm1 = gamma[i+1] * P[i+1]
    divsd   %xmm1, %xmm0   # xmm0 = z

    # Check U[i+2] < U[i]
    #   U[i+2] at q + 56*(i+2+3) + 8 = q + 56*(i+5) + 8 = q + 56*i + 280 + 8 = q + 56*i + 288 = r11 + 288
    #   U[i] at r11 + 176
    movsd   288(%r11), %xmm1
    movsd   176(%r11), %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lelse3

    # U[i+2] < U[i], compute val
    # val1 = clamp((0.85 - beta) / 0.10, 0, 1)
    movsd   .LC2(%rip), %xmm1
    subsd   %xmm3, %xmm1
    movsd   .LC3(%rip), %xmm2
    divsd   %xmm2, %xmm1

    # Clamp to [0, 1]
    movsd   .LC4(%rip), %xmm2
    ucomisd %xmm2, %xmm1
    jb      .Lclamp0_3
    jmp     .LnoClamp0_3
.Lclamp0_3:
    movsd   %xmm2, %xmm1
.LnoClamp0_3:
    movsd   .LC0(%rip), %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lclamp1_3
    jmp     .LnoClamp1_3
.Lclamp1_3:
    movsd   %xmm2, %xmm1
.LnoClamp1_3:

    # val2 = min((0.75 - z) / 0.50, 1)
    movsd   .LC5(%rip), %xmm2
    subsd   %xmm0, %xmm2
    movsd   .LC6(%rip), %xmm0
    divsd   %xmm0, %xmm2

    # Cap at 1
    movsd   .LC0(%rip), %xmm0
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
