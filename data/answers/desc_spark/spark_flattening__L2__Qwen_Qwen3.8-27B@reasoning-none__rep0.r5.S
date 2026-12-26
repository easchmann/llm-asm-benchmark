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
    pushq   %r15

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

    # base_j = q + 56*(j+3)
    # 56 * (j+3) = 56*j + 168
    leaq    168(%r13,%r15,8), %r14  # r14 = q + 56*(j+3)

    # For cell j:
    #   p_j = r14 + 32
    #   u_j = r14 + 8
    #   gamma_j = r14 + 40

    # For j:
    #   p_{j+1}: cell j+1, pressure = (r14 + 56) + 32 = r14 + 88
    #   p_{j-1}: cell j-1, pressure = (r14 - 56) + 32 = r14 - 24
    #   p_{j+2}: cell j+2, pressure = (r14 + 112) + 32 = r14 + 144
    #   p_{j-2}: cell j-2, pressure = (r14 - 112) + 32 = r14 - 80
    #   u_{j+1}: (r14 + 56) + 8 = r14 + 64
    #   u_{j-1}: (r14 - 56) + 8 = r14 - 48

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
    # max(xmm0, eta): if |diff| < eta, use eta
    cmpltsd .Leta(%rip), %xmm0
    jae     .Ldenom_ok
    movsd   .Leta(%rip), %xmm0
.Ldenom_ok:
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

    # min(1, xmm0): if xmm0 > 1, use 1
    cmpltsd .Lone(%rip), %xmm0
    ja      .La_below_1
    movsd   .Lone(%rip), %xmm0
    jmp     .La_clamped
.La_below_1:
.La_clamped:
    # max(0, xmm0): if xmm0 < 0, use 0
    xorps   %xmm1, %xmm1           # 0.0
    cmpltsd %xmm1, %xmm0
    ja      .La_pos
    movsd   %xmm1, %xmm0
.La_pos:
    # xmm0 = a_j

    # 6. Compute f_j
    # Load u_{j+1} and u_{j-1}
    movsd   64(%r14), %xmm1        # u_{j+1}
    movsd   -48(%r14), %xmm2       # u_{j-1}

    # Compute min(1, (0.75 - Z_j) / 0.50)
    movsd   .Lzero75(%rip), %xmm3  # 0.75
    subsd   %xmm4, %xmm3           # 0.75 - Z_j
    divsd   .Lzero50(%rip), %xmm3  # (0.75 - Z_j) / 0.50

    # min(1, xmm3): if xmm3 > 1, use 1
    cmpltsd .Lone(%rip), %xmm3
    ja      .Lz_below_1
    movsd   .Lone(%rip), %xmm3
    jmp     .Lz_clamped
.Lz_below_1:
.Lz_clamped:
    # xmm3 = min(1, (0.75 - Z_j)/0.50)

    # max(a_j, xmm3) where a_j is in %xmm0
    cmpltsd %xmm3, %xmm0
    ja      .Luse_xmm0
    movsd   %xmm3, %xmm0
.Luse_xmm0:
    # xmm0 = max(a_j, min(1, (0.75 - Z_j)/0.50))

    # Now, if u_{j+1} < u_{j-1}, f_j = xmm0, else f_j = 1.0
    cmpltsd %xmm2, %xmm1           # if u_{j+1} < u_{j-1}
    ja      .Luse_max_val
    movsd   .Lone(%rip), %xmm0
.Luse_max_val:
    # xmm0 = f_j

    # 7. Update running min: xmm7 = min(xmm7, xmm0)
    cmpltsd %xmm0, %xmm7
    ja      .Lkeep_running
    movsd   %xmm0, %xmm7
.Lkeep_running:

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
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

# Constants
.align 8
.Lmask:  .quad 0x7FFFFFFFFFFFFFFF
.Leta:   .quad 0x3469225722000000
.Lone:   .quad 1.0
.Lzero85: .quad 0.85
.Lzero75: .quad 0.75
.Lzero10: .quad 0.10
.Lzero50: .quad 0.50

.size spark_flattening, .-spark_flattening
