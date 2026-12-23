    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r8
    pushq %r9
    subq $16, %rsp
    andq $-32, %rsp

    movq %rdi, %r12        # n
    movq %rsi, %r13        # q
    movq %rdx, %r14        # flat

    movq $0, %rcx          # i
    testq %r12, %r12
    je .Ldone

.Louter:
    # i = %rcx
    movsd $1.0, %xmm15     # m = 1.0

    # j loop: j = i-1, i, i+1
    movq %rcx, %r15
    movq $-1, %rax          # j offset relative to i
.Ljloop:
    # j = i + %rax, where %rax is -1, 0, 1
    # cell j in q: index = (j+3)*7
    # we need j-2, j-1, j, j+1, j+2 as cell indices
    # cell k in q: base = q + 56*(k+3)

    # Let base_j = (j+3)*7, where j = i + %rax
    # So j+3 = i + %rax + 3
    # For cell k, offset in q = 56*(k+3)

    # Compute j+3 = i + %rax + 3
    movq %r15, %rdx
    addq %rax, %rdx
    addq $3, %rdx           # rdx = j+3

    # For cell k, q offset = 56 * (k+3)
    # k = j-2 => k+3 = j+1 = rdx - 1
    # k = j-1 => k+3 = j+2 = rdx
    # k = j   => k+3 = j+3 = rdx + 1
    # k = j+1 => k+3 = j+4 = rdx + 2
    # k = j+2 => k+3 = j+5 = rdx + 3

    # Load pressures: p[k] = q[7*(k+3)+4]
    # p[j-2] = q[7*(rdx-1)+4]
    # p[j-1] = q[7*rdx+4]
    # p[j]   = q[7*(rdx+1)+4]
    # p[j+1] = q[7*(rdx+2)+4]
    # p[j+2] = q[7*(rdx+3)+4]

    # Compute base addresses
    lea (%r13, %rdx, 8), %rsi   # rsi = q + 8*(j+3) ... wait, we need 7 doubles per cell = 56 bytes
    # Actually: offset for cell k = 56*(k+3)
    # Let me recompute: cell index in array = k+3, each cell is 7 doubles = 56 bytes
    # q + 56*(k+3)

    # Let me redo:
    # rdx = j+3
    # k = j-2: k+3 = j+1 = rdx-1
    # k = j-1: k+3 = j+2 = rdx
    # k = j:   k+3 = j+3 = rdx+1  -- wait no!
    # 
    # Wait, I need to be more careful.
    # Cell i is stored at q + 56*(i+3)
    # So for a cell with index c, its base in q is q + 56*(c+3)
    #
    # j = i + %rax
    # For cell j: base = q + 56*(j+3)
    # For cell j-1: base = q + 56*(j-1+3) = q + 56*(j+2)
    # For cell j-2: base = q + 56*(j+1)
    # For cell j+1: base = q + 56*(j+4)
    # For cell j+2: base = q + 56*(j+5)
    #
    # So if I let B = j+3, then:
    # cell j-2: q + 56*B - 56*2 = q + 56*(B-2)  ... wait
    # cell j-2: k = j-2, k+3 = j+1 = B-2? No: j+3 = B, so j+1 = B-2. Yes.
    # cell j-1: k = j-1, k+3 = j+2 = B-1
    # cell j:   k = j,   k+3 = j+3 = B
    # cell j+1: k = j+1, k+3 = j+4 = B+1
    # cell j+2: k = j+2, k+3 = j+5 = B+2

    # So:
    # B = j+3 = (i + %rax) + 3
    # I already have rdx = j+3 = B

    # Load pressures (offset 4 within cell, so 32 bytes from cell base)
    # p[j-2] at q + 56*(B-2) + 32
    # p[j-1] at q + 56*(B-1) + 32
    # p[j]   at q + 56*B + 32
    # p[j+1] at q + 56*(B+1) + 32
    # p[j+2] at q + 56*(B+2) + 32

    movq %rdx, %rdi
    movq $56, %rax
    imulq %rax, %rdi          # rdi = 56*B
    addq %r13, %rdi           # rdi = q + 56*B = base of cell j

    # p[j] at rdi + 32
    # p[j-1] at rdi - 56 + 32 = rdi - 24
    # p[j-2] at rdi - 112 + 32 = rdi - 80
    # p[j+1] at rdi + 56 + 32 = rdi + 88
    # p[j+2] at rdi + 112 + 32 = rdi + 144

    movsd 32(%rdi), %xmm0      # p[j]
    movsd -24(%rdi), %xmm1     # p[j-1]
    movsd -80(%rdi), %xmm2     # p[j-2]
    movsd 88(%rdi), %xmm3      # p[j+1]
    movsd 144(%rdi), %xmm4     # p[j+2]

    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5         # p[j+1] - p[j-1]
    andpd %xmm5, %xmm5        # This doesn't give abs... need to use xor or maxsd
    # Actually for abs: use mask or just check sign
    # Let me use: d1 = max(x, -x) where x = p[j+1]-p[j-1]
    # Simpler: use the fact that |a| = a if a>=0 else -a
    # Or use AND with sign mask:
    # For double, sign bit is bit 63. 
    # abs(x): load sign mask, and with it, then xor with (mask >> 1)
    # Let me just use a simpler approach with cmpsd and movsd

    # Actually, let me use a different approach. 
    # d1 = |p[j+1] - p[j-1]|
    # I'll compute x = p[j+1] - p[j-1], then d1 = (x >= 0) ? x : -x

    # x is in xmm5 = p[j+1] - p[j-1]
    # Use: movsd $1.0, tmp; d1 = (x >= 0) ? x : -x
    # Or use: abs via sign manipulation
    # movapd sign_mask; andpd with x; xorpd with (mask >> 1)

    # Let me define sign mask: 0x8000000000000000
    # For simplicity, let me just compare:
    # cmpsd %xmm5, %xmm5 -> no that's silly
    # 
    # Better: use the AND approach
    # |x| = (x & ~SIGN) | (SIGN & -x)? No.
    # |x| = (x | SIGN) - SIGN? No.
    # 
    # The trick: 
    # mask = (x >> 63) & 1  (extended to all bits)
    # abs = (x - mask) | (mask & x)
    # But we don't have integer shift on xmm easily without convert.
    #
    # Simpler: just use conditional
    # Since these are runtime values, let me just do:
    # if x < 0, negate

    # Actually, I'll use a cleaner approach. Let me reload and compute properly.
    # For |a-b|, I can do:
    # t = a - b
    # |t| via: use a mask register

    # Let me use: 
    # movd $0xFFFFFFFF, %eax
    # punpckldq to make 0xFFFFFFFFFFFFFFFF
    # Then andpd and xorpd

    # Hmm, this is getting complex. Let me just use a small helper with cmpsd.
    # Actually, for performance in this scalar code, let me just do:
    # d1: 
    #   x = p[j+1] - p[j-1]
    #   if x < 0, x = -x
    # d2 similarly

    # Let me restructure. I'll compute each abs using a few instructions.

    # For d1 = |p[j+1] - p[j-1]|:
    # xmm5 = p[j+1] - p[j-1]
    # I need |xmm5|

    # For d2 = |p[j+2] - p[j-2]|:
    # xmm6 = p[j+2] - p[j-2] = xmm4 - xmm2

    movsd %xmm4, %xmm6
    subsd %xmm2, %xmm6         # xmm6 = p[j+2] - p[j-2]

    # Now compute |xmm5| and |xmm6|
    # I'll use the sign mask approach
    # 0x8000000000000000 as a 64-bit constant

    # Load sign mask into a register
    movd $0x8000000000000000, %xmm7
    punpckldq %xmm7, %xmm7     # xmm7 = [0x8000000000000000, 0x8000000000000000]

    # |xmm5|:
    # mask = andpd(xmm5, xmm7)  -- this gives either 0 or -0x8000000000000000
    # Actually: 
    # sign_mask = xmm5 & SIGN_BIT
    # abs = (xmm5 - sign_mask) | (sign_mask ^ SIGN_BIT) ... no
    # 
    # Standard: 
    # abs(x) = (x - sign) | (sign & 0x7FFF...)  where sign = x & 0x8000...
    # 
    # Let me just do it step by step for xmm5:
    movapd %xmm5, %xmm8
    andpd %xmm7, %xmm8         # xmm8 = xmm5 & SIGN (either 0.0 or -0.0... actually the bit pattern)
    # Now: abs = (xmm5 - xmm8) | (xmm8 XOR SIGN)
    # SIGN XOR SIGN = 0, so if xmm5 is positive, xmm8=0, abs = xmm5 | 0 = xmm5
    # If xmm5 is negative, xmm8 = SIGN (negative zero as bits), 
    #   xmm5 - xmm8: negative - (-0) = negative... that's wrong
    #
    # I think I'm overcomplicating. Let me just use:
    # abs(x): 
    #   t = x
    #   if t < 0, t = -t
    # Using cmpsd:
    #   cmpsd %xmm0, %xmm5  (compare with 0)
    #   jge skip
    #   negsd %xmm5, %xmm5
    #
    # But this uses branches. For a clean assembly, branches are fine.

    # Let me just do it with branches for clarity.
    # d1 = |xmm5|
    movsd %xmm5, %xmm9         # save xmm5 for now? No, let me work directly.
    # Actually let me just compute abs inline.

    # Compute |xmm5|:
    # I'll use: if xmm5 < 0, negate
    # But I want to keep the original for potential use... I don't.
    # Let me just negate if negative.

    # For d1 (xmm5):
    # I'll use a branch
    # But actually, let me use a branchless approach with maxsd:
    # |x| = max(x, -x)
    # So: negate xmm5 into tmp, then d1 = max(xmm5, tmp)
    movsd %xmm5, %xmm10
    negsd %xmm10, %xmm10
    maxsd %xmm10, %xmm5        # xmm5 = max(xmm5, -xmm5) = |xmm5|

    # For d2 (xmm6):
    movsd %xmm6, %xmm10
    negsd %xmm10, %xmm10
    maxsd %xmm10, %xmm6        # xmm6 = |xmm6|

    # Now:
    # d1 = xmm5, d2 = xmm6
    # beta = d1 / max(d2, 1e-99)
    # z = d1 / (gamma[j] * p[j])
    # gamma[j] = q + 56*(j+3) + 40 (offset 5 in cell)
    # p[j] = xmm0

    # Load gamma[j]
    movsd 40(%rdi), %xmm11     # gamma[j]

    # max(d2, 1e-99)
    movsd $1e-99, %xmm12
    maxsd %xmm12, %xmm6        # xmm6 = max(d2, 1e-99)

    # beta = d1 / max_d2
    divsd %xmm6, %xmm5         # xmm5 = beta

    # gamma[j] * p[j]
    mulsd %xmm0, %xmm11        # xmm11 = gamma[j] * p[j]

    # z = d1 / (gamma[j] * p[j])
    # Need another copy of d1
    movsd %xmm5, %xmm12        # wait, xmm5 is now beta
    # I need d1 again. Let me reload or save.
    # d1 = |p[j+1] - p[j-1]|
    # Let me recompute or save it.
    # Actually, let me save d1 before using it for beta.

    # Let me restructure: save d1 first.
    # I already overwrote xmm5 with beta. Let me reload d1.
    # d1 = |p[j+1] - p[j-1]|
    # I have p[j+1] = xmm3, p[j-1] = xmm1
    movsd %xmm3, %xmm12
    subsd %xmm1, %xmm12        # p[j+1] - p[j-1]
    movsd %xmm12, %xmm10
    negsd %xmm10, %xmm10
    maxsd %xmm10, %xmm12       # xmm12 = d1

    # z = d1 / (gamma[j] * p[j])
    divsd %xmm11, %xmm12       # xmm12 = z

    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    # (0.85 - 0.75) = 0.1
    # f = max(0, min(1, (0.85 - beta) / 0.1))

    # (0.85 - beta)
    movsd $0.85, %xmm10
    subsd %xmm5, %xmm10        # 0.85 - beta

    # / 0.1
    movsd $0.1, %xmm11
    divsd %xmm11, %xmm10       # (0.85 - beta) / 0.1

    # min(1, ...)
    movsd $1.0, %xmm11
    minsd %xmm11, %xmm10       # min(1, (0.85-beta)/0.1)

    # max(0, ...)
    movsd $0.0, %xmm11
    maxsd %xmm11, %xmm10       # f = max(0, min(1, (0.85-beta)/0.1))

    # Now check: if u[j+1] < u[j-1]
    # u[k] = x-velocity = offset 1 in cell = 8 bytes from cell base
    # u[j+1] at q + 56*(j+4) + 8 = rdi + 56 + 8 = rdi + 64
    # u[j-1] at q + 56*(j+2) + 8 = rdi - 56 + 8 = rdi - 48

    movsd 64(%rdi), %xmm13     # u[j+1]
    movsd -48(%rdi), %xmm14    # u[j-1]

    cmpsd %xmm14, %xmm13       # compare u[j+1] with u[j-1]
    jl .Lless                   # if u[j+1] < u[j-1]
    # else: f = 1
    movsd $1.0, %xmm10
    jmp .Lafter_u
.Lless:
    # f = max(f, min(1, (0.75 - z) / (0.75 - 0.25)))
    # (0.75 - 0.25) = 0.5
    # (0.75 - z) / 0.5
    movsd $0.75, %xmm11
    subsd %xmm12, %xmm11       # 0.75 - z
    movsd $0.5, %xmm14
    divsd %xmm14, %xmm11       # (0.75 - z) / 0.5
    # min(1, ...)
    movsd $1.0, %xmm14
    minsd %xmm14, %xmm11
    # max(f, ...)
    maxsd %xmm11, %xmm10       # f = max(old_f, new_value)
.Lafter_u:
    # m = min(m, f)
    minsd %xmm10, %xmm15       # m = min(m, f)

    # Next j
    addq $1, %rax
    testq $1, %rax
    jle .Ljloop

    # Store m to flat[i]
    movsd %xmm15, 0(%r14, %rcx, 8)

    # Next i
    addq $1, %rcx
    cmpq %r12, %rcx
    jl .Louter

.Ldone:
    addq $16, %rsp
    popq %r9
    popq %r8
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size spark_flattening, .-spark_flattening
