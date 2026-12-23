/* spark_flattening: x86-64 GNU as (AT&T), System V ABI
 *   void spark_flattening(long n, const double *q, double *flat);
 *
 * Cell c (-3 <= c <= n+2) lives at q + 56*(c+3); within a cell:
 *   u (x-velocity) at +8, p (pressure) at +32, gamma at +40.
 *
 * f_j is computed once for each j = -1..n. A rolling window of the last
 * two f values gives min(f_{i-1}, f_i, f_{i+1}) for i = j-1 once f_j is known.
 */

    .text
    .globl spark_flattening
    .type  spark_flattening, @function

spark_flattening:
    pushq  %rbx
    pushq  %r13
    pushq  %r14
    pushq  %r15

    movq   %rdi, %r14              # r14 = n
    movq   %rdx, %r13              # r13 = output pointer (flat[i], i = j-1)
    leaq   112(%rsi), %r15         # r15 = pointer to cell j, starting at j = -1
    movq   $-1, %rbx               # rbx = j

    movsd  C085(%rip), %xmm9       # xmm9 = 0.85 - 0.75 (denominator of a_j)
    subsd  C075(%rip), %xmm9

    xorpd  %xmm13, %xmm13          # f_{j-2}
    xorpd  %xmm14, %xmm14          # f_{j-1}

.Lloop:
    # ---- compute f_j into xmm6 (cell pointer in r15) ----
    movsd  88(%r15), %xmm0         # p_{j+1}
    subsd  -24(%r15), %xmm0        # p_{j+1} - p_{j-1}
    andpd  ABSMASK(%rip), %xmm0    # Dp_j = |p_{j+1} - p_{j-1}|

    movsd  144(%r15), %xmm1        # p_{j+2}
    subsd  -80(%r15), %xmm1        # p_{j+2} - p_{j-2}
    andpd  ABSMASK(%rip), %xmm1
    maxsd  ETA(%rip), %xmm1        # den = max(eta, |...|)

    movapd %xmm0, %xmm2
    divsd  %xmm1, %xmm2            # b_j = Dp / den

    movsd  40(%r15), %xmm3         # gamma_j
    mulsd  32(%r15), %xmm3         # gamma_j * p_j
    movapd %xmm0, %xmm4
    divsd  %xmm3, %xmm4            # Z_j = Dp / (gamma_j * p_j)

    movsd  C085(%rip), %xmm5       # 0.85
    subsd  %xmm2, %xmm5            # 0.85 - b_j
    divsd  %xmm9, %xmm5            # / (0.85 - 0.75)
    minsd  ONE(%rip), %xmm5
    maxsd  ZERO(%rip), %xmm5       # a_j = clamp to [0,1]

    movsd  C075(%rip), %xmm6       # 0.75
    subsd  %xmm4, %xmm6            # 0.75 - Z_j
    divsd  C05(%rip), %xmm6        # / (0.75 - 0.25)
    minsd  ONE(%rip), %xmm6        # min(1, ...)
    maxsd  %xmm5, %xmm6            # max(a_j, min(1, ...))

    movsd  -48(%r15), %xmm7        # u_{j-1}
    ucomisd 64(%r15), %xmm7        # compare u_{j-1} with u_{j+1}
    jbe    .Lone                   # not (u_{j-1} > u_{j+1}) -> f_j = 1
    jmp    .Ldone
.Lone:
    movsd  ONE(%rip), %xmm6
.Ldone:
    # ---- xmm6 now holds f_j ----

    cmpq   $1, %rbx
    jl     .Lskip                  # no output for j = -1 or j = 0
    movapd %xmm13, %xmm8           # f_{i-1}
    minsd  %xmm14, %xmm8           # min with f_i
    minsd  %xmm6, %xmm8            # min with f_{i+1}
    movsd  %xmm8, (%r13)           # flat[i]
    addq   $8, %r13
.Lskip:
    movapd %xmm14, %xmm13          # shift window
    movapd %xmm6, %xmm14

    addq   $56, %r15               # next cell
    incq   %rbx
    cmpq   %r14, %rbx
    jle    .Lloop                  # continue while j <= n

    popq   %r15
    popq   %r14
    popq   %r13
    popq   %rbx
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
ABSMASK:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .p2align 3
ETA:
    .double 1e-99
C085:
    .double 0.85
C075:
    .double 0.75
C05:
    .double 0.5
ONE:
    .double 1.0
ZERO:
    .double 0.0

    .section .note.GNU-stack,"",@progbits
