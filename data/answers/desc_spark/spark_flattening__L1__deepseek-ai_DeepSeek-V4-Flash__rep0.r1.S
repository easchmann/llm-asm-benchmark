    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    # Arguments:
    #   rdi = n
    #   rsi = q
    #   rdx = flat
    
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp               # align stack to 16 bytes

    # We'll use:
    #   rdi = n (kept)
    #   rsi = q
    #   rdx = flat
    #   r8  = current cell index i (0..n-1)
    #   r9  = temp pointer for q
    #   r10 = inner loop counter j
    #   r11 = temp for addressing

    xorl %r8d, %r8d             # i = 0

.Louter_loop:
    cmp %rdi, %r8
    jge .Ldone

    # Initialize m = 1.0 (double)
    movsd .Lone(%rip), %xmm15   # m = 1.0

    # Inner loop for j = i-1, i, i+1
    leaq -1(%r8), %r10          # j = i-1
    jmp .Linner_entry

.Linner_loop:
    # Compute base pointer for cell j
    movq %r10, %rax
    addq $3, %rax               # j+3
    imulq $7, %rax              # 7*(j+3)
    leaq (%rsi,%rax,8), %r9     # r9 = q + 7*(j+3)*8

    # Load p[j+1], p[j-1]
    movsd 256(%r9), %xmm0       # p[j+1]  (offset 7*4+4 = 32 relative to j+3? actually 7*(j+4)+4 - 7*(j+3) = 7+4 = 11? No: base = 7*(j+3)*8
    # p[j+1] = q[7*(j+4)+4] = q[7j+28+4] = q[7j+32]
    # base = q[7j+21] → relative = (7j+32 - 7j-21)*8 = 11*8 = 88
    # Oops, let's do offsets properly.
    # base offset in doubles = 7*(j+3) = 7j+21
    # p[j+1] = 7*(j+4)+4 = 7j+28+4 = 7j+32 → diff = 11 doubles → 88 bytes
    # p[j-1] = 7*(j+2)+4 = 7j+14+4 = 7j+18 → diff = -3 doubles → -24 bytes
    # p[j+2] = 7*(j+5)+4 = 7j+35+4 = 7j+39 → diff = 18 doubles → 144 bytes
    # p[j-2] = 7*(j+1)+4 = 7j+7+4 = 7j+11 → diff = -10 doubles → -80 bytes
    # gamma[j] = 7*(j+3)+5 = 7j+21+5 = 7j+26 → diff = 5 doubles → 40 bytes
    # p[j]   = 7*(j+3)+4 = 7j+21+4 = 7j+25 → diff = 4 doubles → 32 bytes
    # u[j+1] = 7*(j+4)+1 = 7j+28+1 = 7j+29 → diff = 8 doubles → 64 bytes
    # u[j-1] = 7*(j+2)+1 = 7j+14+1 = 7j+15 → diff = -6 doubles → -48 bytes

    movsd 88(%r9), %xmm0        # p[j+1]
    movsd -24(%r9), %xmm1       # p[j-1]

    # d1 = |p[j+1] - p[j-1]|
    subsd %xmm1, %xmm0
    andpd .Labsmask(%rip), %xmm0   # absolute value

    # Load p[j+2], p[j-2]
    movsd 144(%r9), %xmm2       # p[j+2]
    movsd -80(%r9), %xmm3       # p[j-2]

    # d2 = |p[j+2] - p[j-2]|
    subsd %xmm3, %xmm2
    andpd .Labsmask(%rip), %xmm2

    # beta = d1 / max(d2, 1e-99)
    movsd .L1e99(%rip), %xmm4   # 1e-99
    maxsd %xmm4, %xmm2
    divsd %xmm2, %xmm0          # xmm0 = beta

    # Save beta in xmm8
    movapd %xmm0, %xmm8

    # Compute z = d1 / (gamma[j] * p[j])
    # Recompute d1 (we still have it in xmm0? No, we overwrote it with beta)
    # So recompute d1
    movsd 88(%r9), %xmm0        # p[j+1]
    movsd -24(%r9), %xmm1       # p[j-1]
    subsd %xmm1, %xmm0
    andpd .Labsmask(%rip), %xmm0   # d1

    movsd 40(%r9), %xmm5        # gamma[j]  (offset 40 bytes)
    movsd 32(%r9), %xmm6        # p[j]      (offset 32 bytes)
    mulsd %xmm6, %xmm5          # gamma[j]*p[j]
    divsd %xmm5, %xmm0          # xmm0 = z

    # Now compute f
    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    movsd .Lc85(%rip), %xmm1    # 0.85
    subsd %xmm8, %xmm1          # 0.85 - beta
    movsd .Lc10(%rip), %xmm2    # 0.10 (0.85-0.75)
    divsd %xmm2, %xmm1          # (0.85 - beta)/0.10

    # min(1, that)
    movsd .Lone(%rip), %xmm3
    minsd %xmm3, %xmm1
    # max(0, that)
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm1          # xmm1 = f0

    # Check u[j+1] < u[j-1]
    movsd 64(%r9), %xmm2        # u[j+1]  (offset 64)
    movsd -48(%r9), %xmm3       # u[j-1]  (offset -48)

    ucomisd %xmm3, %xmm2        # compare u[j+1] vs u[j-1]
    jae .Lno_ufix

    # u[j+1] < u[j-1]
    # f = max(f, min(1, (0.75 - z) / (0.75 - 0.25)))
    movsd .Lc75(%rip), %xmm4    # 0.75
    subsd %xmm0, %xmm4          # 0.75 - z
    movsd .Lc50(%rip), %xmm5    # 0.50
    divsd %xmm5, %xmm4          # (0.75 - z)/0.50

    movsd .Lone(%rip), %xmm6
    minsd %xmm6, %xmm4          # min(1, that)
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm4          # max(0, that)
    maxsd %xmm1, %xmm4          # max(f0, this) → xmm4 = updated f
    jmp .Lafter_fix

.Lno_ufix:
    movsd .Lone(%rip), %xmm4    # f = 1

.Lafter_fix:
    # m = min(m, f) – xmm15 holds current m
    minsd %xmm4, %xmm15

    # Next j
    incq %r10

.Linner_entry:
    leaq 1(%r8), %rax           # i+1
    cmp %rax, %r10
    jle .Linner_loop

    # Store flat[i] = m
    movsd %xmm15, (%rdx,%r8,8)

    # Next i
    incq %r8
    jmp .Louter_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lone:
    .double 1.0
.L1e99:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc75:
    .double 0.75
.Lc50:
    .double 0.50
.Lc10:
    .double 0.10

    .size spark_flattening, .-spark_flattening
