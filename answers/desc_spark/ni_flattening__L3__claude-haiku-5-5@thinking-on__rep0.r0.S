/*
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * rdi = n, rsi = q, rdx = flat
 * Cell i (i from -2 to n+1) starts at byte offset 56*(i+2) in q.
 * r8 points at cell i, so cell i+c is at r8 + 56*c, and within a cell:
 *   +8 = x-velocity, +32 = pressure, +40 = gamma.
 */

    .section .rodata
    .align 8
.LC_085:  .double 0.85
.LC_010:  .double 0.10
.LC_075:  .double 0.75
.LC_050:  .double 0.50
.LC_1:    .double 1.0
.LC_1e99: .double 1e-99

    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm6                 # xmm6 = absolute-value mask
    movsd   .LC_1e99(%rip), %xmm7       # xmm7 = 1e-99 (floor for denominator)
    xorpd   %xmm9, %xmm9                # xmm9 = 0.0

    leaq    112(%rsi), %r8              # r8 -> cell 0 (offset 56*2)
    xorl    %ecx, %ecx                  # i = 0

.Lloop:
    # d = |p(i+1) - p(i-1)|
    movsd   88(%r8), %xmm0              # p(i+1)
    subsd   -24(%r8), %xmm0             # - p(i-1)
    andpd   %xmm6, %xmm0                # xmm0 = d

    # e = max(|p(i+2) - p(i-2)|, 1e-99)
    movsd   144(%r8), %xmm1             # p(i+2)
    subsd   -80(%r8), %xmm1             # - p(i-2)
    andpd   %xmm6, %xmm1
    maxsd   %xmm7, %xmm1

    # b = d / e
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2                # xmm2 = b

    # z = d / (gamma_i * p_i)
    movsd   40(%r8), %xmm3              # gamma_i
    mulsd   32(%r8), %xmm3              # * p_i
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4                # xmm4 = z

    # Condition: vx(i+1) < vx(i)  <=>  vx(i) > vx(i+1) (ordered)
    movsd   8(%r8), %xmm5               # vx(i)
    comisd  64(%r8), %xmm5              # compare with vx(i+1)
    jbe     .Lone                       # not strictly greater (or unordered) -> 1

    # t1 = clamp((0.85 - b) / 0.10, 0, 1)
    movsd   .LC_085(%rip), %xmm8
    subsd   %xmm2, %xmm8
    divsd   .LC_010(%rip), %xmm8
    maxsd   %xmm9, %xmm8
    minsd   .LC_1(%rip), %xmm8

    # t2 = min((0.75 - z) / 0.50, 1)
    movsd   .LC_075(%rip), %xmm10
    subsd   %xmm4, %xmm10
    divsd   .LC_050(%rip), %xmm10
    minsd   .LC_1(%rip), %xmm10

    # flat = min(max(t1, t2), 1)
    maxsd   %xmm10, %xmm8
    minsd   .LC_1(%rip), %xmm8

    movsd   %xmm8, (%rdx,%rcx,8)
    jmp     .Lnext

.Lone:
    movsd   .LC_1(%rip), %xmm8
    movsd   %xmm8, (%rdx,%rcx,8)

.Lnext:
    addq    $56, %r8                    # advance to cell i+1
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening
    .section .note.GNU-stack,"",@progbits
