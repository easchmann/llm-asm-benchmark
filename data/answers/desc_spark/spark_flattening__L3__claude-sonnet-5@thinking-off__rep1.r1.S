.text
.globl spark_flattening
.type spark_flattening,@function

# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat

spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # q base
    movq    %rdx, %r14      # flat base
    xorq    %r15, %r15      # i = 0

.Lloop_i:
    cmpq    %r12, %r15
    jge     .Lloop_done

    # value for j = i-1
    leaq    -1(%r15), %r8
    call    .Lcompute_val
    movsd   %xmm0, %xmm1        # running min

    # value for j = i
    movq    %r15, %r8
    call    .Lcompute_val
    minsd   %xmm0, %xmm1

    # value for j = i+1
    leaq    1(%r15), %r8
    call    .Lcompute_val
    minsd   %xmm0, %xmm1

    movsd   %xmm1, (%r14, %r15, 8)

    incq    %r15
    jmp     .Lloop_i

.Lloop_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12

.Ldone:
    ret

# Internal helper (same translation unit, not an external call; uses 'call' to
# a local label purely as a code-reuse mechanism within this function).
# Input: %r8 = j (signed cell index). %r13 = q base pointer.
# Output: %xmm0 = computed value.
# Clobbers: rax, rcx, xmm0-xmm7
.Lcompute_val:
    leaq    3(%r8), %rcx
    imulq   $56, %rcx
    addq    %r13, %rcx           # rcx -> &q[cell j], 7 doubles per cell

    movsd   32(%rcx), %xmm4       # pressure(j)

    movsd   56+32(%rcx), %xmm0    # p(j+1)
    movsd   -56+32(%rcx), %xmm1   # p(j-1)
    subsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm6
    andpd   .Lmask_abs(%rip), %xmm6   # d = |p(j+1)-p(j-1)|

    movsd   112+32(%rcx), %xmm0   # p(j+2)
    movsd   -112+32(%rcx), %xmm1  # p(j-2)
    subsd   %xmm1, %xmm0
    andpd   .Lmask_abs(%rip), %xmm0   # |p(j+2)-p(j-2)|

    movsd   .Lmin_beta_den(%rip), %xmm3
    maxsd   %xmm3, %xmm0          # denom = max(|..|, 1e-99)
    movsd   %xmm6, %xmm1
    divsd   %xmm0, %xmm1          # beta = d/denom
    movsd   %xmm1, %xmm7          # save beta

    movsd   40(%rcx), %xmm0       # gamma(j)
    mulsd   %xmm4, %xmm0          # gamma * p(j)
    movsd   %xmm6, %xmm1
    divsd   %xmm0, %xmm1          # z = d / (gamma*p(j))
    movapd  %xmm1, %xmm0          # xmm0 = z

    movsd   56+8(%rcx), %xmm2     # xvel(j+1)
    movsd   -56+8(%rcx), %xmm3    # xvel(j-1)
    ucomisd %xmm3, %xmm2          # compare xvel(j+1) vs xvel(j-1): flags = xmm2 - xmm3
    jae     .Lcompute_val_one     # if xvel(j+1) >= xvel(j-1) -> value = 1

    movsd   .Lc85(%rip), %xmm1
    subsd   %xmm7, %xmm1          # 0.85 - beta
    mulsd   .Lscale010(%rip), %xmm1  # /0.10  (multiply by 10)
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm1          # clamp lower bound 0
    movsd   .Lone(%rip), %xmm2
    minsd   %xmm2, %xmm1          # clamp upper bound 1   -> term1

    movsd   .Lc75(%rip), %xmm3
    subsd   %xmm0, %xmm3          # 0.75 - z
    mulsd   .Lscale050(%rip), %xmm3  # /0.50 (multiply by 2)
    minsd   %xmm2, %xmm3          # cap at 1              -> term2

    maxsd   %xmm3, %xmm1          # value = max(term1, term2)
    movsd   %xmm1, %xmm0
    ret

.Lcompute_val_one:
    movsd   .Lone(%rip), %xmm0
    ret

.size spark_flattening, .-spark_flattening

.section .rodata
.align 16
.Lmask_abs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Lmin_beta_den:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc75:
    .double 0.75
.Lone:
    .double 1.0
.Lscale010:
    .double 10.0
.Lscale050:
    .double 2.0
