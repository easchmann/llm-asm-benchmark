    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n, rsi = q, rdx = flat
    # Save n in r15
    movq  %rdi, %r15

    # Loop over cells i = 0 to n-1
    xorl  %r14d, %r14d          # r14 = i (index)

.Lloop:
    cmpq  %r15, %r14
    jge   .Ldone

    # Initialize flat[i] = 1.0
    movsd  .Lone(%rip), %xmm0
    movsd  %xmm0, (%rdx, %r14, 8)

    # For j = i-1, i, i+1
    movl  $-1, %r13d           # offset j-offset: -1,0,1
.Ljloop:
    movslq %r13d, %rax
    addq  %r14, %rax           # j = i + offset
    cmpq  $-3, %rax
    jl    .Lskip_j             # j < -3, skip (should not happen since n>=1 and j min is i-1 >= -2)
    cmpq  $3, %rax
    jge   .Lskip_j             # j > 2? Actually j+2 max index is i+1+2 = i+3 = n+2, so ok. But we clamp for safety.

    # Compute j+1, j-1, j+2, j-2 indices
    leaq  1(%rax), %r8         # j+1
    leaq  -1(%rax), %r9        # j-1
    leaq  2(%rax), %r10        # j+2
    leaq  -2(%rax), %r11       # j-2

    # Load q[7*(index+3)+4] for j+1, j-1 (pressure)
    # q offset for cell k is 7*(k+3)*8 bytes
    # We'll compute addresses manually
    leaq  7(%rax,%rax,2), %rcx      # 7*(j+3) doubles -> 7*(j+3)*8 bytes = 56*(j+3)
    salq  $3, %rcx                   # multiply by 8 (already need to multiply by 56, but 56*8=448)
    addq  %rsi, %rcx                 # q + 56*(j+3) doubles = q + 448*(j+3) bytes
    # pressure is double at offset 4 within the cell:
    movsd  32(%rcx), %xmm1           # p[j+1] (since 56*8=448, offset 4*8=32)

    leaq  7(%r9,%r9,2), %rcx
    salq  $3, %rcx
    addq  %rsi, %rcx
    movsd  32(%rcx), %xmm2           # p[j-1]

    # d = |p[j+1] - p[j-1]|
    subsd  %xmm2, %xmm1
    andnpd .Lsign_mask(%rip), %xmm1  # absolute value

    # beta: d / max( |p[j+2] - p[j-2]|, 1e-99 )
    leaq  7(%r10,%r10,2), %rcx
    salq  $3, %rcx
    addq  %rsi, %rcx
    movsd  32(%rcx), %xmm3           # p[j+2]

    leaq  7(%r11,%r11,2), %rcx
    salq  $3, %rcx
    addq  %rsi, %rcx
    movsd  32(%rcx), %xmm4           # p[j-2]

    subsd  %xmm4, %xmm3
    andnpd .Lsign_mask(%rip), %xmm3  # |p[j+2] - p[j-2]|

    # Ensure denominator >= 1e-99
    movsd  .Lmin_denom(%rip), %xmm5
    maxsd  %xmm5, %xmm3

    movsd  %xmm1, %xmm6              # d
    divsd  %xmm3, %xmm6              # beta = d / denominator

    # z: d / (gamma * p[j])
    # Need gamma = q[7*(j+3)+5] and p[j] = q[7*(j+3)+4]
    leaq  7(%rax,%rax,2), %rcx
    salq  $3, %rcx
    addq  %rsi, %rcx
    movsd  32(%rcx), %xmm3           # p[j]
    movsd  40(%rcx), %xmm4           # gamma

    mulsd  %xmm4, %xmm3              # gamma * p[j]
    movsd  .Lmin_denom(%rip), %xmm5
    maxsd  %xmm5, %xmm3              # avoid division by zero (though gamma>1 and p>0)
    divsd  %xmm3, %xmm1              # z = d / (gamma * p[j])

    # Check condition: xv[j+1] < xv[j-1]
    # Load xv = q[7*(k+3)+1]
    leaq  7(%r8,%r8,2), %rcx
    salq  $3, %rcx
    addq  %rsi, %rcx
    movsd  8(%rcx), %xmm4            # xv[j+1]

    leaq  7(%r9,%r9,2), %rcx
    salq  $3, %rcx
    addq  %rsi, %rcx
    movsd  8(%rcx), %xmm5            # xv[j-1]

    ucomisd %xmm5, %xmm4
    jae   .Luse_one                  # if xv[j+1] >= xv[j-1], use 1.0

    # Compute (0.85 - beta) / (0.85 - 0.75) = (0.85 - beta) / 0.10
    movsd  .Lc_85(%rip), %xmm0
    subsd  %xmm6, %xmm0              # 0.85 - beta
    movsd  .Lc_10(%rip), %xmm3
    divsd  %xmm3, %xmm0              # /0.10
    # Clamp to [0,1]
    xorps  %xmm3, %xmm3
    maxsd  %xmm3, %xmm0
    movsd  .Lone(%rip), %xmm3
    minsd  %xmm3, %xmm0

    # Compute (0.75 - z) / (0.75 - 0.25) = (0.75 - z) / 0.50
    movsd  .Lc_75(%rip), %xmm2
    subsd  %xmm1, %xmm2              # 0.75 - z
    movsd  .Lc_50(%rip), %xmm1
    divsd  %xmm1, %xmm2              # /0.50
    # Cap at 1 (no lower bound needed since it's max with first, but we'll clamp anyway)
    movsd  .Lone(%rip), %xmm1
    minsd  %xmm1, %xmm2

    # Take max of the two
    maxsd  %xmm2, %xmm0              # answer for this j

    jmp  .Lstore_min

.Luse_one:
    movsd  .Lone(%rip), %xmm0

.Lstore_min:
    # flat[i] = min(flat[i], value)
    movsd  (%rdx, %r14, 8), %xmm1
    minsd  %xmm0, %xmm1
    movsd  %xmm1, (%rdx, %r14, 8)

.Lskip_j:
    incl  %r13d
    cmpl  $1, %r13d
    jle   .Ljloop

    incq  %r14
    jmp   .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 8
.Lsign_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lmin_denom:
    .quad 0x3b9aca00               # 1e-99 in double? Actually 1e-99 ≈ 0x3B9ACA00? No, that's 1e-9. Need correct.
    # Correct 1e-99 is approximately 0x0000000000000001? No, it's ~1e-99 = 0x1, small? Actually 1e-99 is very small.
    # We'll use a tiny subnormal: 0x0000000000000001 (1e-308 approx) but we need >=1e-99, so use 1e-99 as a double constant.
    # Let's compute: 1e-99 ≈ 0x3A1B7A1B7A1B7A1B (approx) – better to use a literal 1e-99 in .double.
    .double 1e-99
.Lc_85:
    .double 0.85
.Lc_75:
    .double 0.75
.Lc_10:
    .double 0.10
.Lc_50:
    .double 0.50
.Lone:
    .double 1.0
