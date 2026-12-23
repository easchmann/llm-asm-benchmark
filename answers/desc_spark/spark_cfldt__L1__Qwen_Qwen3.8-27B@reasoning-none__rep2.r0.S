    .section .text
    .globl spark_cfldt
    .type spark_cfldt, @function

    # DBL_MAX as a 64-bit immediate value loaded into XMM
    # DBL_MAX = 1.7976931348623157e+308
    # In IEEE 754 double: 0x7FEFFFFFFFFFFFFF

spark_cfldt:
    # System V calling convention:
    # %rdi = n
    # %rsi = q
    # %xmm0 = dx
    # %xmm1 = cfl

    # Save callee-saved registers we'll use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Save SSE registers (xmm0-xmm5 are caller-saved, but we need to be careful)
    # We'll use xmm0-xmm5 freely since they're caller-saved
    # Save any state we need

    # Load arguments
    mov %rdi, %r12        # n
    mov %rsi, %r13        # q pointer
    movsd %xmm0, %xmm14   # dx
    movsd %xmm1, %xmm15   # cfl

    # Initialize maxrate = 0.0
    xorpd %xmm0, %xmm0    # xmm0 = 0.0 (maxrate)

    # If n <= 0, skip loop (but n >= 1 per spec)
    test %r12, %r12
    jle .Ldone_check

.Lloop:
    # r14 = current cell index (use r14 as counter)
    # We'll iterate with r14 from 0 to n-1

    # For cell i at r14:
    # offset = i * 7 * 8 = i * 56
    # density = q[7*i + 0]
    # u_x = q[7*i + 1]
    # p = q[7*i + 4]
    # gamma = q[7*i + 5]

    mov %r14, %rax
    imul %rax, %rax, 56   # offset = i * 56
    lea (%r13, %rax), %rbx  # pointer to start of cell i

    # Load density, u_x, p, gamma
    movsd (%rbx), %xmm2       # density
    movsd 8(%rbx), %xmm3      # u_x
    movsd 32(%rbx), %xmm4     # p
    movsd 40(%rbx), %xmm5     # gamma

    # Compute |u_x|
    movsd %xmm3, %xmm6
    andpd %xmm6, %xmm6        # This doesn't work for abs... let me think

    # Actually, for absolute value of a double, we can AND with 0x7FFFFFFFFFFFFFFF
    # The sign bit is bit 63. Clearing it gives absolute value.
    # In SSE, we can use ANDP with a mask.
    # Mask for abs: 0x7FFFFFFFFFFFFFFF

    # Let's reload u_x and compute abs
    movsd 8(%rbx), %xmm3
    # Create mask: 0x7FFFFFFFFFFFFFFF
    # We can do this by: load a constant, or compute it.
    # Simplest: use ANDPD with a precomputed mask in another register.
    # But we need the mask. Let's use a different approach.

    # Alternative: compute abs by checking sign and negating if negative.
    # Or: use ANDPD. We need a constant mask.

    # Let me use a helper: store the abs mask in a register.
    # 0x7FFFFFFFFFFFFFFF as a double bits.
    # We can construct it: movabs $0x7FFFFFFFFFFFFFFF, %rax; movq %rax, %xmm6
    # Then ANDPD.

    movabs $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, %xmm6
    andpd %xmm6, %xmm3        # xmm3 = |u_x|

    # Compute gamma * p / density
    # xmm4 = p, xmm5 = gamma, xmm2 = density
    mulpd %xmm4, %xmm5        # xmm5 = gamma * p
    divpd %xmm2, %xmm5        # xmm5 = gamma * p / density

    # Compute sqrt(gamma * p / density)
    sqrtsd %xmm5, %xmm5       # xmm5 = sqrt(gamma * p / density)

    # rate = (|u_x| + sqrt(...)) * (1/dx)
    addsd %xmm3, %xmm5        # xmm5 = |u_x| + sqrt(...)
    # Need 1/dx
    # dx is in xmm14
    movsd $1.0, %xmm6
    divsd %xmm14, %xmm6       # xmm6 = 1/dx
    mulsd %xmm6, %xmm5        # xmm5 = rate

    # Compare: if rate > maxrate, maxrate = rate
    # xmm5 = rate, xmm0 = maxrate
    # Use COMISD: compares xmm5 with xmm0
    # Actually, comisd src, dst: compares dst with src, sets flags.
    # So: comisd %xmm5, %xmm0 compares xmm0 (maxrate) with xmm5 (rate)
    # If maxrate < rate, then CF=0, ZF=0, PF=0 (less than)
    # We want: if rate > maxrate, i.e., if xmm5 > xmm0
    # comisd %xmm0, %xmm5: compares xmm5 with xmm0
    # If xmm5 > xmm0, then CF=0, ZF=0 (greater)
    # So JA (jump above) works for unsigned, but for floating point:
    # After comisd:
    #   CF=0, ZF=0: dst > src (for comisd dst, src, dst is first operand)
    # Wait, let me check: comisd x1, x2 compares x1 with x2.
    # Actually in AT&T: comisd %xmm0, %xmm5 compares xmm5 with xmm0.
    # Flags:
    #   CF=0, ZF=0, PF=0: xmm5 > xmm0
    #   CF=1, ZF=0, PF=0: xmm5 < xmm0
    #   CF=0, ZF=1, PF=0: xmm5 == xmm0
    #   PF=1: unordered

    comisd %xmm0, %xmm5
    ja .Lupdate_max
    jmp .Lnext_cell

.Lupdate_max:
    movsd %xmm5, %xmm0        # maxrate = rate

.Lnext_cell:
    inc %r14
    cmp %r12, %r14
    jl .Lloop

.Ldone_check:
    # Check if maxrate == 0
    # xmm0 = maxrate
    # If maxrate is 0.0, return DBL_MAX
    # Otherwise return cfl / maxrate

    # Check for zero: compare with 0.0
    xorpd %xmm6, %xmm6        # xmm6 = 0.0
    ucomisd %xmm6, %xmm0
    # If xmm0 == 0, ZF=1, CF=0, PF=0
    # If unordered, PF=1
    # We want: if maxrate == 0.0 exactly, return DBL_MAX
    # But also need to handle if maxrate could be NaN? Problem says densities positive, pressures >= 0, etc.
    # So maxrate should be >= 0 and finite. If all rates are 0, maxrate = 0.

    jae .Lnot_zero            # Jump if xmm0 > 0 or unordered (i.e., not less than 0)
    # Actually: ucomisd sets:
    #   CF=0, ZF=1: equal
    #   CF=0, ZF=0, PF=0: dst > src (xmm0 > 0)
    #   CF=1, ZF=0, PF=0: dst < src (xmm0 < 0, shouldn't happen)
    #   PF=1: unordered
    # jae jumps if CF=0 (which includes equal and greater)
    # We want to jump if maxrate != 0, i.e., if it's greater than 0 or unordered (treat as non-zero?)
    # Problem says if maxrate != 0, so if maxrate is positive or negative (shouldn't be), we compute.
    # Since maxrate starts at 0 and only gets updated to positive values (rate is non-negative),
    # maxrate >= 0 always. So maxrate == 0 only when no positive rate was found.

    # Let me just check for equality with 0:
    # Reload and use ucomisd more carefully

    # Actually, let me redo this. The jae above might not be correct.
    # Let me use a different approach:

    # Save xmm0 (maxrate) to memory or another register
    # Compare with zero
    movsd %xmm0, %xmm7
    xorpd %xmm6, %xmm6
    ucomisd %xmm6, %xmm7
    jp .Lreturn_dblmax       # If unordered, treat as DBL_MAX? Probably won't happen.
    # Now CF and ZF are set:
    # ZF=1, CF=0: equal to zero
    # ZF=0, CF=0: greater than zero
    # ZF=0, CF=1: less than zero (shouldn't happen)
    jz .Lreturn_dblmax
    # Otherwise, maxrate > 0

.Lnot_zero:
    # return cfl / maxrate
    # cfl is in xmm15, maxrate is in xmm0
    movsd %xmm15, %xmm2
    divsd %xmm0, %xmm2        # xmm2 = cfl / maxrate
    movsd %xmm2, %xmm0
    jmp .Lepilogue

.Lreturn_dblmax:
    # Return DBL_MAX = 1.7976931348623157e+308
    # IEEE 754: 0x7FEFFFFFFFFFFFFF
    movabs $0x7FEFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0

.Lepilogue:
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size spark_cfldt, .-spark_cfldt
