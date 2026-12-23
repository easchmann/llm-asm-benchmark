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

    movq %rdi, %rcx          # rcx = n (loop counter)

    # Precompute some useful constants
    xorl %r8d, %r8d          # i = 0 (zero-extended)

.Lloop:
    # Compute base addresses for cells i-2 .. i+2
    # Cell offset = (cell_index + 2) * 56 bytes
    # We'll compute r9 = &q[i*56] = cell i-2 base
    movq %r8, %rax           # rax = i
    imulq $56, %rax, %rax    # rax = i*56 (bytes)
    leaq (%rsi,%rax), %r9    # r9 = &q[i*56] = cell i-2

    # cell i-1: offset +56
    leaq 56(%r9), %r10       # r10 = cell i-1
    # cell i: offset +112
    leaq 112(%r9), %r11      # r11 = cell i
    # cell i+1: offset +168
    leaq 168(%r9), %r12      # r12 = cell i+1
    # cell i+2: offset +224
    leaq 224(%r9), %r13      # r13 = cell i+2

    # Load needed values:
    # Pressure field index 4 (offset 32)
    movsd 32(%r10), %xmm0    # p[i-1]
    movsd 32(%r12), %xmm1    # p[i+1]
    movsd 32(%r9),  %xmm2    # p[i-2]
    movsd 32(%r13), %xmm3    # p[i+2]
    movsd 32(%r11), %xmm4    # p[i]
    # Gamma field index 5 (offset 40)
    movsd 40(%r11), %xmm5    # gamma[i]
    # x-velocity field index 1 (offset 8)
    movsd 8(%r11), %xmm6     # vx[i]
    movsd 8(%r12), %xmm7     # vx[i+1]

    # Compute d = |p[i+1] - p[i-1]|
    subsd %xmm0, %xmm1       # p[i+1] - p[i-1]
    movapd %xmm1, %xmm8
    andpd .Labs_mask(%rip), %xmm8   # abs
    movapd %xmm8, %xmm0      # d in xmm0

    # Compute denom1 = max(|p[i+2] - p[i-2]|, 1e-99)
    subsd %xmm2, %xmm3       # p[i+2] - p[i-2]
    andpd .Labs_mask(%rip), %xmm3   # abs
    maxsd .Lmin_val(%rip), %xmm3    # max with 1e-99

    # b = d / denom1
    divsd %xmm3, %xmm0       # b in xmm0

    # z = d / (gamma * p[i])
    mulsd %xmm4, %xmm5       # gamma * p[i]
    divsd %xmm5, %xmm8       # d / (gamma*p) = z (xmm8 still holds original d)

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
    minsd %xmm3, %xmm2       # second = min(second, 1)

    # max
    maxsd %xmm2, %xmm1       # flat = max(first, second)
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
