.text
.globl spark_flattening
.type spark_flattening,@function

# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat

spark_flattening:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub $8, %rsp            # align stack (6 pushes = 48 bytes, +8 = 56, call needs 16-align before call instr; we don't call external funcs so fine, but keep stack sane)

    mov %rdi, %r15           # n
    mov %rsi, %r14           # q base
    mov %rdx, %r13           # flat base

    xor %r12, %r12            # i = 0

.Lloop_i:
    cmp %r15, %r12
    jge .Ldone

    lea -1(%r12), %rbp
    call .Lcompute_f
    movsd %xmm0, %xmm3        # f_{i-1}

    mov %r12, %rbp
    call .Lcompute_f
    movsd %xmm0, %xmm4         # f_i

    lea 1(%r12), %rbp
    call .Lcompute_f
    movsd %xmm0, %xmm5         # f_{i+1}

    minsd %xmm4, %xmm3
    minsd %xmm5, %xmm3

    movsd %xmm3, (%r13, %r12, 8)

    inc %r12
    jmp .Lloop_i

.Ldone:
    add $8, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# .Lcompute_f: input rbp = j (signed 64-bit index), r14 = q base pointer
# output: xmm0 = f_j
# Clobbers: rax, rcx, rsi, xmm0-xmm7
# Preserves: r12,r13,r14,r15,rbp handled by caller via lea before call (rbp set, not needed to preserve across calls since caller reloads it each time)
.Lcompute_f:
    # cell address for index k: r14 + 56*(k+3)   (56 = 7*8 bytes per cell)
    # fields: +0 density, +8 u, +16 v, +24 w, +32 pressure, +40 gamma, +48 e

    # j-2
    lea -2(%rbp), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %r14, %rax
    movsd 32(%rax), %xmm1       # p_{j-2}

    # j+2
    lea 2(%rbp), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %r14, %rax
    movsd 32(%rax), %xmm2        # p_{j+2}

    # j-1
    lea -1(%rbp), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %r14, %rax
    movsd 32(%rax), %xmm6        # p_{j-1}
    movsd 8(%rax), %xmm7         # u_{j-1}

    # j+1
    lea 1(%rbp), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %r14, %rax
    movsd 32(%rax), %xmm3        # p_{j+1}
    movsd 8(%rax), %xmm4         # u_{j+1}

    # j
    lea 3(%rbp), %rax
    imul $56, %rax, %rax
    add %r14, %rax
    movsd 32(%rax), %xmm5        # p_j
    movsd 40(%rax), %xmm0        # gamma_j

    # Now we have:
    # xmm1 = p_{j-2}, xmm2 = p_{j+2}, xmm6=p_{j-1}, xmm7=u_{j-1},
    # xmm3=p_{j+1}, xmm4=u_{j+1}, xmm5=p_j, xmm0=gamma_j

    sub $64, %rsp              # scratch stack space for spilling values

    movsd %xmm1, 0(%rsp)        # p_{j-2}
    movsd %xmm2, 8(%rsp)        # p_{j+2}
    movsd %xmm6, 16(%rsp)       # p_{j-1}
    movsd %xmm7, 24(%rsp)       # u_{j-1}
    movsd %xmm3, 32(%rsp)       # p_{j+1}
    movsd %xmm4, 40(%rsp)       # u_{j+1}
    movsd %xmm5, 48(%rsp)       # p_j
    movsd %xmm0, 56(%rsp)       # gamma_j

    # dp = |p_{j+1} - p_{j-1}|
    movsd 32(%rsp), %xmm0
    subsd 16(%rsp), %xmm0
    andpd .Lsignmask(%rip), %xmm0    # abs
    movsd %xmm0, %xmm1              # xmm1 = dp

    # denom2 = |p_{j+2} - p_{j-2}|
    movsd 8(%rsp), %xmm2
    subsd 0(%rsp), %xmm2
    andpd .Lsignmask(%rip), %xmm2
    # denom = max(eta, denom2)
    movsd .Leta(%rip), %xmm3
    maxsd %xmm2, %xmm3               # xmm3 = max(eta,denom2)

    # b = dp / denom
    movsd %xmm1, %xmm4
    divsd %xmm3, %xmm4               # xmm4 = b

    # Z = dp / (gamma_j * p_j)
    movsd 56(%rsp), %xmm5            # gamma_j
    mulsd 48(%rsp), %xmm5            # gamma_j * p_j
    movsd %xmm1, %xmm6
    divsd %xmm5, %xmm6               # xmm6 = Z

    # a = clamp01((0.85 - b)/0.10)
    movsd .Lc85(%rip), %xmm7
    subsd %xmm4, %xmm7               # 0.85 - b
    mulsd .Linv010(%rip), %xmm7      # /0.10  (mul by 10)
    # clamp to [0,1]
    movsd .Lzero(%rip), %xmm0
    maxsd %xmm0, %xmm7
    movsd .Lone(%rip), %xmm0
    minsd %xmm0, %xmm7                # xmm7 = a

    # compare u_{j+1} < u_{j-1}
    movsd 40(%rsp), %xmm0             # u_{j+1}
    movsd 24(%rsp), %xmm2              # u_{j-1}
    comisd %xmm2, %xmm0                # compare u_{j+1} vs u_{j-1}
    jae .Lf_is_one

    # g = clamp01((0.75 - Z)/0.50)
    movsd .Lc75(%rip), %xmm3
    subsd %xmm6, %xmm3                 # 0.75 - Z
    mulsd .Linv050(%rip), %xmm3        # * (1/0.5) = *2
    movsd .Lzero(%rip), %xmm0
    maxsd %xmm0, %xmm3
    movsd .Lone(%rip), %xmm0
    minsd %xmm0, %xmm3                  # xmm3 = g

    # f = max(a, g)
    movsd %xmm7, %xmm0
    maxsd %xmm3, %xmm0
    jmp .Lf_done

.Lf_is_one:
    movsd .Lone(%rip), %xmm0

.Lf_done:
    add $64, %rsp
    ret

.section .rodata
.align 16
.Lsignmask: .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
.align 8
.Leta:      .double 1e-99
.Lone:      .double 1.0
.Lzero:     .double 0.0
.Lc85:      .double 0.85
.Linv010:   .double 10.0
.Lc75:      .double 0.75
.Linv050:   .double 2.0
