.text
.globl spark_flattening
.type spark_flattening,@function

# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
#
# cell layout: 7 doubles per cell: density, vx, vy, vz, pressure, gamma, ie
# q index for cell k (k from -3 to n+2): base + 7*(k+3)*8
#
# helper: compute per-cell value(j) for j in [-1..n] range used (i-1..i+1)
# but we just compute directly for each i from 0..n-1, computing f(i-1), f(i), f(i+1)
# with simple scalar code reading from q via offsets.

spark_flattening:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # rdi = n, rsi = q, rdx = flat
    mov %rdi, %r15          # n
    mov %rsi, %r14          # q
    mov %rdx, %r13          # flat

    xor %rbx, %rbx          # i = 0

    movsd .Lc085(%rip), %xmm8
    movsd .Lc075(%rip), %xmm9
    movsd .Lc025(%rip), %xmm10
    movsd .Lone(%rip), %xmm11
    movsd .Lzero(%rip), %xmm12
    movsd .Leps(%rip), %xmm13

.Lloop_i:
    cmp %r15, %rbx
    jge .Ldone

    # compute f(i-1), f(i), f(i+1) -> xmm0, xmm1, xmm2
    lea -1(%rbx), %r12
    call .Lcompute_f
    movsd %xmm0, %xmm4      # f(i-1)

    mov %rbx, %r12
    call .Lcompute_f
    movsd %xmm0, %xmm5      # f(i)

    lea 1(%rbx), %r12
    call .Lcompute_f
    movsd %xmm0, %xmm6      # f(i+1)

    # min of xmm4, xmm5, xmm6
    minsd %xmm5, %xmm4
    minsd %xmm6, %xmm4

    movsd %xmm4, (%r13, %rbx, 8)

    inc %rbx
    jmp .Lloop_i

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# .Lcompute_f: computes f(j) for cell index in r12 (signed long, can be negative)
# r14 = q base, uses xmm8..xmm13 as constants (preserved)
# returns result in xmm0
# clobbers: xmm0-xmm3, xmm14, xmm15, rax, rcx, rdx(not rdx the arg, local), r8, r9, r10, r11
.Lcompute_f:
    # addresses: cell k -> offset = (k+3)*7*8 = (k+3)*56
    # need pressure(j-2), pressure(j-1), pressure(j+1), pressure(j+2), pressure(j)
    # need vx(j-1), vx(j+1), gamma(j)

    # compute base pointer for j-2, j-1, j, j+1, j+2
    lea -2(%r12), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %r14, %rax          # ptr to cell j-2
    movsd 32(%rax), %xmm14  # pressure(j-2)

    add $56, %rax           # ptr to cell j-1
    movsd 32(%rax), %xmm15  # pressure(j-1)
    movsd 8(%rax), %xmm1    # vx(j-1)

    add $56, %rax           # ptr to cell j
    movsd 32(%rax), %xmm2   # pressure(j)
    movsd 40(%rax), %xmm3   # gamma(j)

    add $56, %rax           # ptr to cell j+1
    movsd 32(%rax), %xmm0   # pressure(j+1)
    movsd 8(%rax), %xmm4    # vx(j+1)

    add $56, %rax           # ptr to cell j+2
    movsd 32(%rax), %xmm5   # pressure(j+2)

    # d = |p(j+1) - p(j-1)|
    movsd %xmm0, %xmm6
    subsd %xmm15, %xmm6
    # abs
    andpd .Lmaskabs(%rip), %xmm6   # xmm6 = d

    # denom = |p(j+2) - p(j-2)|
    movsd %xmm5, %xmm7
    subsd %xmm14, %xmm7
    andpd .Lmaskabs(%rip), %xmm7
    # denom = max(denom, 1e-99)
    maxsd %xmm13, %xmm7

    # beta = d / denom
    movsd %xmm6, %xmm0       # xmm0 = d (reuse)
    divsd %xmm7, %xmm0       # xmm0 = beta

    # z = d / (gamma * pressure(j))
    mulsd %xmm3, %xmm2       # xmm2 = gamma*p(j)
    movsd %xmm6, %xmm3       # xmm3 = d
    divsd %xmm2, %xmm3       # xmm3 = z

    # compare vx(j+1) < vx(j-1) ?
    comisd %xmm1, %xmm4      # compare vx(j+1) (xmm4) vs vx(j-1)(xmm1): sets flags for xmm4 ? xmm1
    jb .Lcompute_less        # jb = below = xmm4 < xmm1 (CF set when xmm4<xmm1)

    # else branch: value = 1
    movsd %xmm11, %xmm0
    ret

.Lcompute_less:
    # val1 = (0.85 - beta)/(0.85-0.75), clamp [0,1]
    movsd %xmm8, %xmm1       # 0.85
    subsd %xmm0, %xmm1       # 0.85 - beta
    movsd .Lc010(%rip), %xmm2
    divsd %xmm2, %xmm1       # val1
    # clamp to [0,1]
    maxsd %xmm12, %xmm1
    minsd %xmm11, %xmm1

    # val2 = (0.75 - z)/(0.75-0.25), capped at 1 (no lower clamp mentioned)
    movsd %xmm9, %xmm2       # 0.75
    subsd %xmm3, %xmm2       # 0.75 - z
    movsd .Lc050(%rip), %xmm3
    divsd %xmm3, %xmm2       # val2
    minsd %xmm11, %xmm2      # cap at 1

    # result = max(val1, val2)
    maxsd %xmm2, %xmm1
    movsd %xmm1, %xmm0
    ret

.size spark_flattening, . - spark_flattening

.section .rodata
.align 16
.Lmaskabs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.align 8
.Lc085: .double 0.85
.Lc075: .double 0.75
.Lc025: .double 0.25
.Lc010: .double 0.10
.Lc050: .double 0.50
.Lone:  .double 1.0
.Lzero: .double 0.0
.Leps:  .double 1e-99
