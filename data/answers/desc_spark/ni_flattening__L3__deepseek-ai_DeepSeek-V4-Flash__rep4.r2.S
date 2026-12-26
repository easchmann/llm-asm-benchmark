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

    # Load constants
    movsd   .Lconst1(%rip), %xmm10    # 0.85
    movsd   .Lconst2(%rip), %xmm11    # 0.75
    movsd   .Lconst3(%rip), %xmm12    # 0.10
    movsd   .Lconst4(%rip), %xmm13    # 0.50
    movsd   .Lconst5(%rip), %xmm14    # 1.0
    movsd   .Lconst6(%rip), %xmm15    # 1e-99
    movsd   .Lconst7(%rip), %xmm9     # 0.0

    xorl    %eax, %eax                # i = 0

.Lloop:
    cmpq    %rax, %rdi
    jle     .Ldone

    # Compute base offset: 7*i
    imulq   $7, %rax, %r8

    # Compute d = |P_{i+1} - P_{i-1}|
    # Cell i-1, pressure at base + 11
    movsd   11(%rsi,%r8,8), %xmm0     # P_{i-1}
    # Cell i+1, pressure at base + 25
    movsd   25(%rsi,%r8,8), %xmm1     # P_{i+1}
    subsd   %xmm1, %xmm0
    andpd   .Labs_mask(%rip), %xmm0   # d = |P_{i+1} - P_{i-1}|

    # Compute denominator for b: |P_{i+2} - P_{i-2}|
    # Cell i-2, pressure at base + 4
    movsd   4(%rsi,%r8,8), %xmm1      # P_{i-2}
    # Cell i+2, pressure at base + 32
    movsd   32(%rsi,%r8,8), %xmm2     # P_{i+2}
    subsd   %xmm2, %xmm1
    andpd   .Labs_mask(%rip), %xmm1   # |P_{i+2} - P_{i-2}|

    # max with 1e-99
    maxsd   %xmm15, %xmm1

    # b = d / max_denom
    divsd   %xmm1, %xmm0

    # Compute z = d / (gamma * P_i)
    # Cell i, pressure at base + 18, gamma at base + 19
    movsd   18(%rsi,%r8,8), %xmm1     # P_i
    movsd   19(%rsi,%r8,8), %xmm2     # gamma_i
    mulsd   %xmm2, %xmm1              # gamma * P_i
    movapd  %xmm0, %xmm3              # copy d
    divsd   %xmm1, %xmm3              # z = d / (gamma * P_i)

    # Check x-velocity condition: vx_{i+1} < vx_i ?
    # Cell i, x-vel at base + 15, Cell i+1, x-vel at base + 22
    movsd   22(%rsi,%r8,8), %xmm1     # vx_{i+1}
    movsd   15(%rsi,%r8,8), %xmm2     # vx_i

    comisd  %xmm1, %xmm2
    jbe     .Lset_one                 # if vx_i >= vx_{i+1}, flat=1

    # Compute flattening
    # (0.85 - b) / 0.10
    movapd  %xmm10, %xmm4             # 0.85
    subsd   %xmm0, %xmm4              # 0.85 - b
    divsd   %xmm12, %xmm4             # / 0.10
    maxsd   %xmm9, %xmm4              # max with 0
    minsd   %xmm14, %xmm4             # min with 1

    # (0.75 - z) / 0.50
    movapd  %xmm11, %xmm5             # 0.75
    subsd   %xmm3, %xmm5              # 0.75 - z
    divsd   %xmm13, %xmm5             # / 0.50
    maxsd   %xmm9, %xmm5              # max with 0
    minsd   %xmm14, %xmm5             # min with 1

    maxsd   %xmm5, %xmm4              # take larger
    movsd   %xmm4, (%rdx,%rax,8)      # flat[i] = result
    jmp     .Lnext

.Lset_one:
    movsd   %xmm14, (%rdx,%rax,8)     # flat[i] = 1.0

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
