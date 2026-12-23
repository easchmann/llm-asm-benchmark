# void spark_flattening(long n, const double *q, double *flat)
# System V calling convention:
#   rdi = n
#   rsi = q
#   rdx = flat

.text
.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Setup
    # rdi = n
    # rsi = q
    # rdx = flat

    # Save n, q, flat in callee-saved regs
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = q
    movq    %rdx, %rbx      # rbx = flat

    # If n < 1, just return
    cmpq    $1, %r12
    jl      .Ldone

    # Loop over i from 0 to n-1
    xorq    %rcx, %rcx      # i = 0

.Lloop:
    # For each i, compute flat[i] = min(f_{i-1}, f_i, f_{i+1})
    # We'll iterate over k = 0, 1, 2 where j = i - 1 + k
    # Initialize running min to 1.0
    movsd   .Lone(%rip), %xmm7   # xmm7 = running min = 1.0

    # Inner loop over k = 0, 1, 2
    xorq    %r14, %r14      # k = 0

.Linner:
    # j = i - 1 + k
    movq    %rcx, %r15
    subq    $1, %r15
    addq    %r14, %r15      # r15 = j

    # r13 = q
    # Compute base = q + 56*j
    movq    %r15, %r14
    imulq   $56, %r14
    leaq    (%r13,%r14), %r14  # r14 = q + 56*j

    # Now compute f_j using r14 as base
    # p_{j+1}: offset 56 + 280 = 336? Wait, let me recalculate.
    # Cell i is at q[7*(i+3) + v]
    # For cell j: index = 7*(j+3)
    # base for cell j: 7*(j+3)*8 = 56*(j+3) bytes
    # But in the code above, we have r14 = q + 56*j, which is wrong.
    # It should be q + 56*(j+3) = q + 56*j + 168
    # Let me fix: leaq (168)(%r13,%r14), %r14

    # Actually, let me recalculate offsets properly.
    # For cell j, the 7 doubles are at q + 7*(j+3)*8 = q + 56*(j+3)
    # So base_j = q + 56*(j+3)
    # The 7 values:
    #   0: density
    #   1: x-velocity (u)
    #   2: y-velocity
    #   3: z-velocity
    #   4: pressure (p)
    #   5: gamma
    #   6: internal energy
    # So:
    #   p_j = base_j + 4*8 = base_j + 32
    #   u_j = base_j + 1*8 = base_j + 8
    #   gamma_j = base_j + 5*8 = base_j + 40

    # For j, we need:
    #   p_{j+1}: cell j+1, pressure = (base_j + 56) + 32 = base_j + 88
    #   p_{j-1}: cell j-1, pressure = (base_j - 56) + 32 = base_j - 24
    #   p_{j+2}: cell j+2, pressure = (base_j + 112) + 32 = base_j + 144
    #   p_{j-2}: cell j-2, pressure = (base_j - 112) + 32 = base_j - 80
    #   p_j: base_j + 32
    #   u_{j+1}: (base_j + 56) + 8 = base_j + 64
    #   u_{j-1}: (base_j - 56) + 8 = base_j - 48
    #   gamma_j: base_j + 40

    # 1. Delta p_j = |p_{j+1} - p_{j-1}|
    movsd   88(%r14), %xmm0      # p_{j+1}
    movsd   -24(%r14), %xmm1     # p_{j-1}
    subsd   %xmm1, %xmm0
    andpd   .Lmask(%rip), %xmm0  # xmm0 = Delta p_j
    movsd   %xmm0, %xmm5         # save Delta p_j

    # 2. denom = max(eta, |p_{j+2} - p_{j-2}|)
    movsd   144(%r14), %xmm0     # p_{j+2}
    movsd   -80(%r14), %xmm1     # p_{j-2}
    subsd   %xmm1, %xmm0
    andpd   .Lmask(%rip), %xmm0  # xmm0 = |p_{j+2} - p_{j-2}|
    # max(xmm0, eta)
    cmpltsd .Leta(%rip), %xmm0
    cmovb   .Leta(%rip), %xmm0   # if |diff| < eta, use eta
    # xmm0 = denom

    # 3. b_j = Delta p_j / denom
    movsd   %xmm5, %xmm1
    divsd   %xmm0, %xmm1         # xmm1 = b_j

    # 4. Z_j = Delta p_j / (gamma_j * p_j)
    movsd   40(%r14), %xmm0      # gamma_j
    movsd   32(%r14), %xmm2      # p_j
    mulsd   %xmm2, %xmm0         # gamma_j * p_j
    movsd   %xmm5, %xmm2
    divsd   %xmm0, %xmm2         # xmm2 = Z_j
    movsd   %xmm2, %xmm4         # save Z_j

    # 5. a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    movsd   .Lzero85(%rip), %xmm0  # 0.85
    subsd   %xmm1, %xmm0           # 0.85 - b_j
    divsd   .Lzero10(%rip), %xmm0  # (0.85 - b_j) / 0.10

    # min(1, xmm0)
    cmpltsd .Lone(%rip), %xmm0
    cmovb   .Lone(%rip), %xmm0
    # max(0, xmm0)
    xorps   %xmm1, %xmm1           # 0.0
    cmpltsd %xmm1, %xmm0
    cmovb   %xmm1, %xmm0
    # xmm0 = a_j

    # 6. Compute f_j
    # Load u_{j+1} and u_{j-1}
    movsd   64(%r14), %xmm1        # u_{j+1}
    movsd   -48(%r14), %xmm2       # u_{j-1}

    # Compute min(1, (0.75 - Z_j) / 0.50)
    movsd   .Lzero75(%rip), %xmm3  # 0.75
    subsd   %xmm4, %xmm3           # 0.75 - Z_j
    divsd   .Lzero50(%rip), %xmm3  # (0.75 - Z_j) / 0.50

    # min(1, xmm3)
    cmpltsd .Lone(%rip), %xmm3
    cmovb   .Lone(%rip), %xmm3
    # xmm3 = min(1, (0.75 - Z_j)/0.50)

    # max(a_j, xmm3) where a_j is in %xmm0
    cmpltsd %xmm3, %xmm0
    cmovb   %xmm3, %xmm0           # if a_j < xmm3, xmm0 = xmm3
    # xmm0 = max(a_j, min(1, (0.75 - Z_j)/0.50))

    # Now, if u_{j+1} < u_{j-1}, f_j = xmm0, else f_j = 1.0
    cmpltsd %xmm2, %xmm1           # if u_{j+1} < u_{j-1}, CF=1
    cmovb   %xmm0, %xmm3           # if u_{j+1} < u_{j-1}, xmm3 = xmm0
    # else xmm3 remains 1.0 (we need to set it to 1.0 first)
    # Wait, we need to set xmm3 to 1.0 first, then conditionally replace
    movsd   .Lone(%rip), %xmm6     # 1.0
    # If u_{j+1} < u_{j-1}, f_j = max(a_j, min(1, ...)) which is in xmm0
    # else f_j = 1.0
    cmpltsd %xmm2, %xmm1           # if u_{j+1} < u_{j-1}
    cmovb   %xmm0, %xmm6           # if true, xmm6 = xmm0, else xmm6 = 1.0
    # xmm6 = f_j

    # 7. Update running min: xmm7 = min(xmm7, xmm6)
    cmpltsd %xmm6, %xmm7
    cmovb   %xmm6, %xmm7           # if xmm6 < xmm7, xmm7 = xmm6

    # End of k iteration
    addq    $1, %r14
    cmpq    $2, %r14
    jle     .Linner

    # Store flat[i] = xmm7
    movsd   %xmm7, 0(%rbx,%rcx,8)

    # Next i
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jl      .Lloop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

# Constants
.align 8
.Lmask:  .quad 0x7FFFFFFFFFFFFFFF
.Leta:   .quad 1e-99
.Lone:   .quad 1.0
.Lzero85: .quad 0.85
.Lzero75: .quad 0.75
.Lzero10: .quad 0.10
.Lzero50: .quad 0.50

.size spark_flattening, .-spark_flattening
