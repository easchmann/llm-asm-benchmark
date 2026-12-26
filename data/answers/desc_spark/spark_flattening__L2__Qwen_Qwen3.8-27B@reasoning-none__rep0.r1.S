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

    # Load constants into XMM registers
    # %xmm9 = mask for absolute value of double (0x7FFFFFFFFFFFFFFF)
    movsd   .Lmask(%rip), %xmm9

    # %xmm10 = 1e-99 (eta)
    movsd   .Leta(%rip), %xmm10

    # %xmm11 = 1.0
    movsd   .Lone(%rip), %xmm11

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
    movsd   %xmm11, %xmm7   # xmm7 = running min = 1.0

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
    # p_{j+1}: r14 + 256
    # p_{j-1}: r14 + 144
    # p_{j+2}: r14 + 312
    # p_{j-2}: r14 + 88
    # p_j: r14 + 200
    # u_{j+1}: r14 + 232
    # u_{j-1}: r14 + 120
    # gamma_j: r14 + 208

    # 1. Delta p_j = |p_{j+1} - p_{j-1}|
    movsd   256(%r14), %xmm0
    movsd   144(%r14), %xmm1
    subsd   %xmm1, %xmm0
    andpd   %xmm9, %xmm0      # xmm0 = Delta p_j
    movsd   %xmm0, %xmm5      # save Delta p_j

    # 2. denom = max(eta, |p_{j+2} - p_{j-2}|)
    movsd   312(%r14), %xmm0
    movsd   88(%r14), %xmm1
    subsd   %xmm1, %xmm0
    andpd   %xmm9, %xmm0      # xmm0 = |p_{j+2} - p_{j-2}|
    # max(xmm0, xmm10) where xmm10 = eta
    cmpltd  %xmm10, %xmm0
    cmovb   %xmm10, %xmm0     # if |diff| < eta, use eta
    # xmm0 = denom

    # 3. b_j = Delta p_j / denom
    movsd   %xmm5, %xmm1
    divsd   %xmm0, %xmm1      # xmm1 = b_j

    # 4. Z_j = Delta p_j / (gamma_j * p_j)
    movsd   208(%r14), %xmm0  # gamma_j
    movsd   200(%r14), %xmm2  # p_j
    mulsd   %xmm2, %xmm0      # gamma_j * p_j
    movsd   %xmm5, %xmm2
    divsd   %xmm0, %xmm2      # xmm2 = Z_j
    movsd   %xmm2, %xmm4      # save Z_j

    # 5. a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    movsd   .Lzero85(%rip), %xmm0  # 0.85
    subsd   %xmm1, %xmm0           # 0.85 - b_j
    movsd   .Lzero10(%rip), %xmm3  # 0.10
    divsd   %xmm3, %xmm0           # (0.85 - b_j) / 0.10

    # min(1, xmm0)
    movsd   %xmm11, %xmm3          # 1.0
    cmpltd  %xmm3, %xmm0
    cmove   %xmm3, %xmm0
    cmova   %xmm3, %xmm0

    # max(0, xmm0)
    xorps   %xmm3, %xmm3           # 0.0
    cmpltd  %xmm3, %xmm0
    cmove   %xmm3, %xmm0
    cmovb   %xmm3, %xmm0
    # xmm0 = a_j

    # 6. Compute f_j
    # Load u_{j+1} and u_{j-1}
    movsd   232(%r14), %xmm1       # u_{j+1}
    movsd   120(%r14), %xmm2       # u_{j-1}

    # Check if u_{j+1} < u_{j-1}
    # cmpltd %xmm2, %xmm1: if xmm1 < xmm2 (i.e., u_{j+1} < u_{j-1}), CF=1, SF=1
    cmpltd  %xmm2, %xmm1

    # Compute min(1, (0.75 - Z_j) / 0.50)
    movsd   .Lzero75(%rip), %xmm3  # 0.75
    subsd   %xmm4, %xmm3           # 0.75 - Z_j
    movsd   .Lzero50(%rip), %xmm6  # 0.50
    divsd   %xmm6, %xmm3           # (0.75 - Z_j) / 0.50

    # min(1, xmm3)
    movsd   %xmm11, %xmm6          # 1.0
    cmpltd  %xmm6, %xmm3
    cmove   %xmm6, %xmm3
    cmova   %xmm6, %xmm3
    # xmm3 = min(1, (0.75 - Z_j)/0.50)

    # max(a_j, xmm3) where a_j is in %xmm0
    # If a_j > xmm3, use a_j, else use xmm3
    cmpltd  %xmm3, %xmm0
    cmove   %xmm3, %xmm0           # if a_j == xmm3, no change
    cmova   %xmm0, %xmm3           # if a_j > xmm3, xmm3 = a_j
    # xmm3 = max(a_j, min(1, (0.75 - Z_j)/0.50))

    # Now, if u_{j+1} < u_{j-1}, f_j = xmm3, else f_j = 1.0
    # We need to check the comparison again since flags may have been clobbered
    # Reload and compare
    movsd   232(%r14), %xmm1       # u_{j+1}
    movsd   120(%r14), %xmm2       # u_{j-1}
    cmpltd  %xmm2, %xmm1           # sets flags

    # If u_{j+1} < u_{j-1} (CF=1, SF=1), f_j = xmm3
    # If u_{j+1} >= u_{j-1} (CF=0 or ZF=1), f_j = 1.0
    movsd   %xmm11, %xmm6          # 1.0
    # cmove: if equal (ZF=1), use 1.0
    cmove   %xmm6, %xmm3
    # cmova: if greater (CF=0, ZF=0), use 1.0
    cmova   %xmm6, %xmm3
    # Now xmm3 = f_j

    # 7. Update running min: xmm7 = min(xmm7, xmm3)
    # If xmm3 < xmm7, xmm7 = xmm3, else keep xmm7
    cmpltd  %xmm7, %xmm3
    cmovb   %xmm3, %xmm7           # if xmm3 < xmm7, xmm7 = xmm3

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
