.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # Function arguments:
    # rdi = n (long)
    # rsi = q (const double*)
    # rdx = flat (double*)

    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # n is at least 1, so we can loop with a counter
    movq %rdi, %rcx          # rcx = n (loop counter)

    # Loop over i from 0 to n-1
    xorl %r8d, %r8d          # i = 0 (zero-extended)

.Lloop:
    # Compute addresses for cells i-1, i, i+1, i+2
    # Each cell = 7 doubles = 56 bytes
    # q is indexed with offset (i+2)*56 for cell i
    # We'll use relative addressing from q base
    movq %r8, %rax           # rax = i
    leaq (%rsi,%rax,8), %r9  # not used directly; better to compute cell base later

    imulq $7, %rax, %rax     # rax = i*7 (double index offset)
    leaq (%rsi,%rax,8), %r10 # r10 = &q[7*i]  -> actually corresponds to offset in q for cell index (i-2?)? We need care.

    # Let's recompute correctly:
    # q layout: q[ (cell_index + 2)*7 + field_index ]
    # For cell i: offset = (i+2)*7 doubles = (i+2)*56 bytes

    # We'll compute base pointers for cells i-2, i-1, i, i+1, i+2
    # directly from rsi
    movq %r8, %rax           # rax = i
    leaq -14(%rax,%rax,7), %rbx   # not correct.

    # Better: use scale with lea
    # Cell i offset = (i+2)*56 bytes = (i+2)*7*8
    # We'll compute addresses on the fly

    # For cell i±k: offset = (i+k+2)*56
    # Let's compute using base pointers:
    movq %r8, %rax           # rax = i
    # cell i-2: (i-2+2)*56 = i*56
    movl $7, %r11d
    imulq %r11, %rax         # rax = i*7 (double index)
    shlq $3, %rax            # rax = i*56 (bytes)

    leaq (%rsi,%rax), %r9    # r9 = &q[i*56] = cell i-2 base

    # cell i-1: (i-1+2)*56 = (i+1)*56
    leaq 56(%r9), %r10       # r10 = &q[(i+1)*56] = cell i-1 base

    # cell i: (i+2)*56 = (i+2)*56
    leaq 112(%r9), %r11      # r11 = &q[(i+2)*56] = cell i base

    # cell i+1: (i+3)*56
    leaq 168(%r9), %r12      # r12 = &q[(i+3)*56] = cell i+1 base

    # cell i+2: (i+4)*56
    leaq 224(%r9), %r13      # r13 = &q[(i+4)*56] = cell i+2 base

    # Now load the needed values:
    # Pressure of cell i-1 (field index 4)
    movsd 32(%r10), %xmm0    # p[i-1]
    # Pressure of cell i+1
    movsd 32(%r12), %xmm1    # p[i+1]
    # Pressure of cell i-2
    movsd 32(%r9), %xmm2     # p[i-2]
    # Pressure of cell i+2
    movsd 32(%r13), %xmm3    # p[i+2]
    # Pressure of cell i (for gamma*z)
    movsd 32(%r11), %xmm4    # p[i]
    # Gamma of cell i (field index 5)
    movsd 40(%r11), %xmm5    # gamma[i]
    # x-velocity of cell i (field index 1)
    movsd 8(%r11), %xmm6     # vx[i]
    # x-velocity of cell i+1
    movsd 8(%r12), %xmm7     # vx[i+1]

    # Compute d = |p[i+1] - p[i-1]|
    subsd %xmm0, %xmm1       # p[i+1] - p[i-1]
    movapd %xmm1, %xmm8
    andpd .Labs_mask(%rip), %xmm8   # abs
    movapd %xmm8, %xmm0      # d in xmm0

    # Compute denom1 = |p[i+2] - p[i-2]|
    subsd %xmm2, %xmm3
    andpd .Labs_mask(%rip), %xmm3   # abs denom1
    maxsd .Lmin_val(%rip), %xmm3    # max with 1e-99

    # b = d / denom1
    divsd %xmm3, %xmm0       # b in xmm0

    # z = d / (gamma * p[i])
    mulsd %xmm4, %xmm5       # gamma * p[i]
    # avoid division by zero if gamma*p[i] too small? spec says no such case.
    divsd %xmm5, %xmm8       # d / (gamma*p) = z (note: xmm8 still holds original d)

    # Check if vx[i+1] < vx[i]
    ucomisd %xmm6, %xmm7     # compare vx[i+1] vs vx[i]
    jae .Lelse

    # Then branch: compute max( (0.85-b)/0.10 clamped 0-1, (0.75-z)/0.50 capped 1 )
    # First term
    movsd .Lc085(%rip), %xmm1
    subsd %xmm0, %xmm1       # 0.85 - b
    divsd .Lc010(%rip), %xmm1 # /0.10
    # clamp to [0,1]
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    movsd .Lc1(%rip), %xmm3
    minsd %xmm3, %xmm1       # first = clamp(first)

    # Second term
    movsd .Lc075(%rip), %xmm2
    subsd %xmm8, %xmm2       # 0.75 - z
    divsd .Lc050(%rip), %xmm2 # /0.50
    # cap at 1 (no lower clamp needed because we take max with first, but spec says capped at 1)
    minsd %xmm3, %xmm2       # second = min(second, 1)

    # max
    maxsd %xmm2, %xmm1       # flat = max(first, second)
    # Now cap at 1 (already ensured)
    jmp .Lstore

.Lelse:
    # flat = 1.0
    movsd .Lc1(%rip), %xmm1

.Lstore:
    # store to flat[i]
    movsd %xmm1, (%rdx,%r8,8)

    # increment i and loop
    incq %r8
    decq %rcx
    jnz .Lloop

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.align 16
.Labs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lc1:       .double 1.0
.Lc085:     .double 0.85
.Lc075:     .double 0.75
.Lc010:     .double 0.10
.Lc050:     .double 0.50
.Lmin_val:  .double 1e-99
