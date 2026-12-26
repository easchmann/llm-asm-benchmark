.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   rdx = flat (double*)

    testq   %rdi, %rdi
    jle     .Ldone

    movapd  .Lconst1(%rip), %xmm14    # 0.85
    movapd  .Lconst2(%rip), %xmm15    # 0.75
    movapd  .Lconst3(%rip), %xmm13    # 0.10
    movapd  .Lconst4(%rip), %xmm12    # 0.50
    movapd  .Lconst5(%rip), %xmm11    # 1.0
    movapd  .Lconst6(%rip), %xmm10    # 1e-99
    movapd  .Lconst7(%rip), %xmm9     # 0.0

    xorl    %eax, %eax                # i = 0

.Lloop:
    cmpq    %rax, %rdi
    jle     .Ldone

    # Process one element at a time (scalar)
    movq    %rax, %rcx                # i

    # Compute d = |P_{i+1} - P_{i-1}|
    # Pressure index = 4
    leaq    (%rcx,%rcx,2), %r8        # 3*i
    leaq    (%r8,%r8,2), %r8          # 9*i  (since 7*i = 8*i - i)
    leaq    (%r8,%rcx), %r8           # 10*i? Actually 7*i = 8*i - i, let's just use imul
    imulq   $7, %rcx, %r8
    # Cell i-1: offset = 7*(i+1) + 4
    leaq    11(%r8), %r9              # 7*i + 7 + 4 = 7*(i+1)+4
    movsd   (%rsi,%r9,8), %xmm0       # P_{i-1}

    # Cell i+1: offset = 7*(i+3) + 4
    leaq    25(%r8), %r9              # 7*i + 21 + 4 = 7*(i+3)+4
    movsd   (%rsi,%r9,8), %xmm1       # P_{i+1}

    subsd   %xmm1, %xmm0
    andpd   .Labs_mask(%rip), %xmm0   # d = |P_{i+1} - P_{i-1}|

    # Compute denominator for b: |P_{i+2} - P_{i-2}|
    # Cell i-2: offset = 7*i + 4
    movsd   (%rsi,%r8,8), %xmm1       # P_{i-2}
    # Cell i+2: offset = 7*(i+4) + 4
    leaq    32(%r8), %r9              # 7*i + 28 + 4 = 7*(i+4)+4
    movsd   (%rsi,%r9,8), %xmm2       # P_{i+2}
    subsd   %xmm2, %xmm1
    andpd   .Labs_mask(%rip), %xmm1   # |P_{i+2} - P_{i-2}|

    # max with 1e-99
    maxsd   %xmm10, %xmm1

    # b = d / max_denom
    divsd   %xmm1, %xmm0

    # Compute z = d / (gamma * P_i)
    # Cell i: offset = 7*(i+2) + 4 for pressure, +5 for gamma
    leaq    18(%r8), %r9              # 7*i + 14 + 4
    movsd   (%rsi,%r9,8), %xmm1       # P_i
    leaq    19(%r8), %r9              # 7*i + 14 + 5
    movsd   (%rsi,%r9,8), %xmm2       # gamma_i
    mulsd   %xmm2, %xmm1              # gamma * P_i
    movsd   %xmm0, %xmm3              # copy d
    divsd   %xmm1, %xmm3              # z = d / (gamma * P_i)

    # Now check x-velocity condition: vx_{i+1} < vx_i ?
    # vx index = 1
    leaq    22(%r8), %r9              # 7*(i+3) + 1 = 7*i + 22
    movsd   (%rsi,%r9,8), %xmm1       # vx_{i+1}

    leaq    15(%r8), %r9              # 7*(i+2) + 1 = 7*i + 15
    movsd   (%rsi,%r9,8), %xmm2       # vx_i

    comisd  %xmm1, %xmm2
    jbe     .Lset_one                 # if vx_i >= vx_{i+1}, flat=1

    # Compute flattening
    # (0.85 - b) / 0.10
    movsd   .Lconst1(%rip), %xmm4     # 0.85
    subsd   %xmm0, %xmm4              # 0.85 - b
    divsd   .Lconst3(%rip), %xmm4     # / 0.10
    maxsd   %xmm9, %xmm4              # max with 0
    minsd   %xmm11, %xmm4             # min with 1

    # (0.75 - z) / 0.50
    movsd   .Lconst2(%rip), %xmm5     # 0.75
    subsd   %xmm3, %xmm5              # 0.75 - z
    divsd   .Lconst4(%rip), %xmm5     # / 0.50
    maxsd   %xmm9, %xmm5              # max with 0
    minsd   %xmm11, %xmm5             # min with 1

    maxsd   %xmm5, %xmm4              # take larger
    movsd   %xmm4, (%rdx,%rcx,8)      # flat[i] = result
    jmp     .Lnext

.Lset_one:
    movsd   .Lconst5(%rip), %xmm0     # 1.0
    movsd   %xmm0, (%rdx,%rcx,8)      # flat[i] = 1

.Lnext:
    incq    %rax
    jmp     .Lloop

.Ldone:
    ret
.size ni_flattening, .-ni_flattening

.section .rodata
.align 16
.Lconst1: .double 0.85
.Lconst2: .double 0.75
.Lconst3: .double 0.10
.Lconst4: .double 0.50
.Lconst5: .double 1.0
.Lconst6: .double 1e-99
.Lconst7: .double 0.0
.Labs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
