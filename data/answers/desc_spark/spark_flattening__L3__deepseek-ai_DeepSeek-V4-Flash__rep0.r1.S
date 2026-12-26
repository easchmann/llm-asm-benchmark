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

    movq  %rdi, %r15          # n
    movq  %rsi, %rbx          # q
    movq  %rdx, %r12          # flat

    xorl  %r14d, %r14d        # i = 0

.Louter_loop:
    cmpq  %r15, %r14
    jge   .Ldone

    # Initialize flat[i] = 1.0
    movsd  .Lone(%rip), %xmm0
    movsd  %xmm0, (%r12, %r14, 8)

    # For j = i-1, i, i+1
    movl  $-1, %r13d          # offset = -1

.Linner_loop:
    movslq %r13d, %rax
    addq  %r14, %rax          # j = i + offset

    # Compute indices
    leaq  -2(%rax), %r8       # j-2
    leaq  -1(%rax), %r9       # j-1
    leaq   1(%rax), %r10      # j+1
    leaq   2(%rax), %r11      # j+2

    # d = |p[j+1] - p[j-1]|
    movq  %r10, %rcx
    addq  $3, %rcx            # j+4
    imulq $56, %rcx, %rcx
    addq  %rbx, %rcx
    movsd  32(%rcx), %xmm1    # p[j+1]

    movq  %r9, %rcx
    addq  $3, %rcx            # j+2
    imulq $56, %rcx, %rcx
    addq  %rbx, %rcx
    movsd  32(%rcx), %xmm2    # p[j-1]

    subsd  %xmm2, %xmm1
    movapd %xmm1, %xmm0       # keep signed d for later (not used)
    andpd  .Labs_mask(%rip), %xmm1  # |d|

    # denom_beta = max(|p[j+2] - p[j-2]|, 1e-99)
    movq  %r11, %rcx
    addq  $3, %rcx            # j+5
    imulq $56, %rcx, %rcx
    addq  %rbx, %rcx
    movsd  32(%rcx), %xmm3    # p[j+2]

    movq  %r8, %rcx
    addq  $3, %rcx            # j+1
    imulq $56, %rcx, %rcx
    addq  %rbx, %rcx
    movsd  32(%rcx), %xmm4    # p[j-2]

    subsd  %xmm4, %xmm3
    andpd  .Labs_mask(%rip), %xmm3  # |diff|
    movsd  .Lmin_denom(%rip), %xmm5
    maxsd  %xmm5, %xmm3       # denom_beta

    # beta = |d| / denom_beta
    movapd %xmm1, %xmm6       # beta
    divsd  %xmm3, %xmm6

    # z = |d| / (gamma * p[j])
    movq  %rax, %rcx
    addq  $3, %rcx            # j+3
    imulq $56, %rcx, %rcx
    addq  %rbx, %rcx
    movsd  32(%rcx), %xmm3    # p[j]
    movsd  40(%rcx), %xmm4    # gamma

    mulsd  %xmm4, %xmm3       # gamma * p[j]
    movsd  .Lmin_denom(%rip), %xmm5
    maxsd  %xmm5, %xmm3
    movapd %xmm1, %xmm7       # z
    divsd  %xmm3, %xmm7       # z = |d| / (gamma * p[j])

    # Check condition: xv[j+1] < xv[j-1]
    movq  %r10, %rcx
    addq  $3, %rcx            # j+4
    imulq $56, %rcx, %rcx
    addq  %rbx, %rcx
    movsd  8(%rcx), %xmm4     # xv[j+1]

    movq  %r9, %rcx
    addq  $3, %rcx            # j+2
    imulq $56, %rcx, %rcx
    addq  %rbx, %rcx
    movsd  8(%rcx), %xmm5     # xv[j-1]

    ucomisd %xmm5, %xmm4
    jae   .Luse_one           # if xv[j+1] >= xv[j-1], use 1.0

    # Compute term1 = clamp((0.85 - beta) / 0.10, 0, 1)
    movsd  .Lc_85(%rip), %xmm0
    subsd  %xmm6, %xmm0       # 0.85 - beta
    divsd  .Lc_10(%rip), %xmm0 # /0.10
    xorps  %xmm3, %xmm3
    maxsd  %xmm3, %xmm0       # max(0, ...)
    movsd  .Lone(%rip), %xmm3
    minsd  %xmm3, %xmm0       # min(1, ...) -> term1

    # Compute term2 = (0.75 - z) / 0.50, capped at 1
    movsd  .Lc_75(%rip), %xmm2
    subsd  %xmm7, %xmm2       # 0.75 - z
    divsd  .Lc_50(%rip), %xmm2 # /0.50
    movsd  .Lone(%rip), %xmm3
    minsd  %xmm3, %xmm2       # min(1, ...) -> term2

    # value = max(term1, term2)
    maxsd  %xmm2, %xmm0
    jmp  .Lstore_min

.Luse_one:
    movsd  .Lone(%rip), %xmm0

.Lstore_min:
    # flat[i] = min(flat[i], value)
    movsd  (%r12, %r14, 8), %xmm1
    minsd  %xmm0, %xmm1
    movsd  %xmm1, (%r12, %r14, 8)

    incl  %r13d
    cmpl  $1, %r13d
    jle   .Linner_loop

    incq  %r14
    jmp   .Louter_loop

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
.Labs_mask:
    .quad 0x7fffffffffffffff
.Lmin_denom:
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
