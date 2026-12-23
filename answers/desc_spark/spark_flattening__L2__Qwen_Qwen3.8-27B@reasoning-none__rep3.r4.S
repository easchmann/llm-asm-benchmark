    .text
    .globl spark_flattening
    .type spark_flattening, @function

    # Constants
    .LC0: .double 1e-99
    .LC1: .double 0.85
    .LC2: .double 0.75
    .LC3: .double 0.25
    .LC4: .double 0.1     # 0.85 - 0.75
    .LC5: .double 0.5     # 0.75 - 0.25
    .LC6: .double 0x7fffffffffffffff, 0x7fffffffffffffff  # fabs mask
    .LC7: .double 0.0
    .LC8: .double 1.0

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10
    pushq %r9
    pushq %r8

    # Load constants into xmm registers
    movsd .LC0, %xmm15    # eta = 1e-99
    movsd .LC1, %xmm14    # 0.85
    movsd .LC2, %xmm13    # 0.75
    movsd .LC3, %xmm12    # 0.25
    movsd .LC4, %xmm11    # 0.1
    movsd .LC5, %xmm10    # 0.5
    movapd .LC6, %xmm9    # fabs mask
    movsd .LC7, %xmm8     # 0.0
    movsd .LC8, %xmm7     # 1.0

    movq %rdi, %r13       # r13 = n
    xorl %ecx, %ecx       # c = i = 0

.Lmain_loop:
    # Compute flat[i] = min(f_{i-1}, f_i, f_{i+1})
    # Compute f_{i-1}
    movl %ecx, %r8d
    subq $1, %r8          # r8 = j = i-1
    call .Lcompute_fj
    movapd %xmm0, %xmm1   # f_{i-1} in xmm1

    # Compute f_i
    movl %ecx, %r8d
    call .Lcompute_fj
    movapd %xmm0, %xmm2   # f_i in xmm2

    # Compute f_{i+1}
    movl %ecx, %r8d
    addq $1, %r8          # r8 = j = i+1
    call .Lcompute_fj
    movapd %xmm0, %xmm3   # f_{i+1} in xmm3

    # flat[i] = min(f_{i-1}, f_i, f_{i+1})
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1

    movl %ecx, %r15d
    leaq 8*(%rdx,%r15,8), %r14
    movsd %xmm1, 0*(%r14)

    # Next i
    addl $1, %ecx
    cmpl %ecx, %r13d
    jl .Lmain_loop

    # Restore registers
    popq %r8
    popq %r9
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    # Helper: compute f_j
    # Input: r8 = j, rsi = q pointer
    # Output: xmm0 = f_j
    # Clobbers: r9, r10, xmm0-xmm15
    .Lcompute_fj:
        # r9 = 7*(j+3) = base index for cell j in q array
        # 7*(j+3) = 7*j + 21
        # We need to compute r9 = 7*j + 21
        # Since j can be negative (i-1 when i=0 gives j=-1), we need to handle that.
        # But j ranges from -1 to n for the three calls.
        # j+3 ranges from 2 to n+3, always positive.
        
        # Compute 7*j:
        # leaq (2*(%r8), %r8, 8), %r9  # r9 = 2*j + 8*j = 10*j? No.
        # Let's do: r9 = j * 7
        # Multiply by 7 = multiply by 8 - multiply by 1
        movq %r8, %r9
        sarq $63, %r9          # r9 = (j < 0) ? -1 : 0, actually for multiplication we want j itself
        # Better: use imul
        imull $7, %r8          # r8 = 7*j, but this destroys r8. Let's save j first.
        # Actually, let's just use a different approach.
        # r10 = j
        movq %r8, %r10         # r10 = j
        imull $7, %r10         # r10 = 7*j
        addq $21, %r10         # r10 = 7*j + 21 = 7*(j+3)
        # Now r10 holds the base index in the q array (in elements, not bytes)
        
        # We need byte offsets. The q array has doubles, so multiply by 8.
        # But we can use scale factor 8 in addressing.
        # Let's convert r10 to byte offset: r9 = r10 * 8
        # Use imul or shift.
        leaq 0(%r10), %r9
        salq $3, %r9           # r9 = r10 * 8 (byte offset into q)
        
        # Now q + r9 is the base address for cell j's data in bytes.
        # Offsets (in bytes) from this base:
        # density: 0, x-velocity: 8, y-velocity: 16, z-velocity: 24, pressure: 32, gamma: 40, internal energy: 48
        
        # dp1 = |p_{j+1} - p_{j-1}|
        # p_{j+1} is in cell j+1, pressure at offset 32. Cell j+1 base = q + 8*(7*(j+1)+3) = q + 8*(7j+7+3) = q + 8*(7j+10)
        # Our base is q + 8*(7j+3), so p_{j+1} is at base + 8*(10-3) = base + 56 bytes? 
        # Wait: 7*(j+1)+3 = 7j+7+3 = 7j+10. Base = 7j+3. Difference = 7. So 7 doubles * 8 = 56 bytes.
        # p_{j-1}: 7*(j-1)+3 = 7j-7+3 = 7j-4. Base = 7j+3. Difference = -7. So -56 bytes.
        
        movsd 56(%rsi,%r9), %xmm0    # p_{j+1}
        movsd -56(%rsi,%r9), %xmm1   # p_{j-1}
        subsd %xmm1, %xmm0
        movapd %xmm0, %xmm2
        andpd %xmm9, %xmm2
        movapd %xmm2, %xmm3            # dp1 in xmm3

        # dp2 = |p_{j+2} - p_{j-2}|
        # p_{j+2}: 7*(j+2)+3 = 7j+14+3 = 7j+17. Diff from base (7j+3) = 14. 14*8 = 112 bytes.
        # p_{j-2}: 7*(j-2)+3 = 7j-14+3 = 7j-11. Diff = -14. -112 bytes.
        movsd 112(%rsi,%r9), %xmm0    # p_{j+2}
        movsd -112(%rsi,%r9), %xmm1   # p_{j-2}
        subsd %xmm1, %xmm0
        movapd %xmm0, %xmm4
        andpd %xmm9, %xmm4
        maxsd %xmm15, %xmm4            # max(eta, dp2)

        # b = dp1 / max(eta, dp2)
        movapd %xmm3, %xmm5
        divsd %xmm4, %xmm5             # b in xmm5

        # Z = dp1 / (gamma_j * p_j)
        # p_j is at offset 32 from base
        # gamma_j is at offset 40 from base
        movsd 32(%rsi,%r9), %xmm0     # p_j
        movsd 40(%rsi,%r9), %xmm1     # gamma_j
        mulsd %xmm0, %xmm1              # gamma_j * p_j
        movapd %xmm3, %xmm6
        divsd %xmm1, %xmm6              # Z in xmm6

        # a = max(0, min(1, (0.85-b)/0.1))
        movapd %xmm14, %xmm0            # 0.85
        subsd %xmm5, %xmm0              # 0.85 - b
        divsd %xmm11, %xmm0             # / 0.1
        maxsd %xmm8, %xmm0              # max(0, ...)
        minsd %xmm7, %xmm0              # min(1, ...)
        movapd %xmm0, %xmm4             # save a in xmm4

        # Check if u_{j+1} < u_{j-1}
        # u is x-velocity, index 1 in each cell, offset 8 from cell base
        # u_{j+1}: base + 56 + 8 = base + 64 bytes? No: cell j+1 base is 56 bytes away, x-vel is at offset 8 in that cell, so 56+8=64.
        # u_{j-1}: cell j-1 base is -56 bytes away, x-vel at offset 8, so -56+8=-48.
        movsd 64(%rsi,%r9), %xmm0      # u_{j+1}
        movsd -48(%rsi,%r9), %xmm1     # u_{j-1}
        comisd %xmm1, %xmm0
        sbb %eax, %eax
        jae .Lno_z_branch                # if u_{j+1} >= u_{j-1}, f_j = 1

        # f_j = max(a, min(1, (0.75 - Z)/0.5))
        movapd %xmm13, %xmm0            # 0.75
        subsd %xmm6, %xmm0              # 0.75 - Z
        divsd %xmm10, %xmm0             # / 0.5
        maxsd %xmm8, %xmm0              # max(0, ...)
        minsd %xmm7, %xmm0              # min(1, ...)
        maxsd %xmm4, %xmm0              # max(a, ...)
        ret

    .Lno_z_branch:
        movsd .LC8, %xmm0                # f_j = 1
        ret

    .size spark_flattening, .-spark_flattening
