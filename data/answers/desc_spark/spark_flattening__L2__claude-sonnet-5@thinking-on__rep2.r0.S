# spark_flattening.S
# void spark_flattening(long n, const double *q, double *flat)
#
# q layout: cells -3..n+2, 7 doubles per cell:
#   0 density, 1 x-vel, 2 y-vel, 3 z-vel, 4 pressure, 5 gamma, 6 internal energy
# cell c address = q + (c+3)*56
#
# AT&T syntax, SysV x86-64 ABI, SSE2/AVX/AVX2 allowed (only SSE2 used here).

.section .rodata
.align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
eta_c:
    .double 1e-99
zero_c:
    .double 0.0
one_c:
    .double 1.0
c085:
    .double 0.85
c075:
    .double 0.75
inv01:
    .double 10.0   # 1 / (0.85-0.75)
inv05:
    .double 2.0    # 1 / (0.75-0.25)

.text

# COMPUTE_F addr_reg
#   addr_reg holds the address of cell (j-2), where cells are 56 bytes apart.
#   Computes f_j into %xmm0. Clobbers %xmm1-%xmm15.
.macro COMPUTE_F addr_reg
    movsd  32(\addr_reg),  %xmm1    # p(j-2)
    movsd  88(\addr_reg),  %xmm2    # p(j-1)   32+56
    movsd  144(\addr_reg), %xmm3    # p(j)     32+112
    movsd  200(\addr_reg), %xmm4    # p(j+1)   32+168
    movsd  256(\addr_reg), %xmm5    # p(j+2)   32+224
    movsd  152(\addr_reg), %xmm6    # gamma(j) 40+112
    movsd  64(\addr_reg),  %xmm7    # u(j-1)   8+56
    movsd  176(\addr_reg), %xmm8    # u(j+1)   8+168

    movapd %xmm4, %xmm9
    subsd  %xmm2, %xmm9             # p(j+1)-p(j-1)
    andpd  abs_mask(%rip), %xmm9    # dp = |...|

    movapd %xmm5, %xmm10
    subsd  %xmm1, %xmm10            # p(j+2)-p(j-2)
    andpd  abs_mask(%rip), %xmm10
    maxsd  eta_c(%rip), %xmm10      # denom = max(eta, |...|)

    movapd %xmm9, %xmm11
    divsd  %xmm10, %xmm11           # b

    movapd %xmm6, %xmm12
    mulsd  %xmm3, %xmm12            # gamma_j * p_j
    movapd %xmm9, %xmm13
    divsd  %xmm12, %xmm13           # Z

    movsd  c085(%rip), %xmm14
    subsd  %xmm11, %xmm14           # 0.85-b
    mulsd  inv01(%rip), %xmm14      # /(0.85-0.75)
    maxsd  zero_c(%rip), %xmm14
    minsd  one_c(%rip), %xmm14      # a = clamp01(...)

    movsd  c075(%rip), %xmm15
    subsd  %xmm13, %xmm15           # 0.75-Z
    mulsd  inv05(%rip), %xmm15      # /(0.75-0.25)
    maxsd  zero_c(%rip), %xmm15
    minsd  one_c(%rip), %xmm15      # t = clamp01(...)

    maxsd  %xmm15, %xmm14           # xmm14 = max(a,t)

    movapd %xmm8, %xmm15
    cmpltsd %xmm7, %xmm15           # mask = (u(j+1) < u(j-1)) ? ~0 : 0

    andpd  %xmm15, %xmm14           # (max(a,t)) & mask
    andnpd one_c(%rip), %xmm15      # (~mask) & 1.0
    orpd   %xmm15, %xmm14           # f = select(mask, max(a,t), 1.0)

    movapd %xmm14, %xmm0
.endm

.globl spark_flattening
.type spark_flattening,@function
spark_flattening:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $32, %rsp          # stack slots: FA=0, FB=8, FC=16 (24 used of 32, 16-aligned)

    mov  %rdi, %r15          # n
    mov  %rsi, %r14          # CP = address of cell -3 (q), represents (j-2) for j=-1
    mov  %rdx, %r12          # flat output pointer

    # compute f(-1) -> FA
    COMPUTE_F %r14
    movsd %xmm0, 0(%rsp)
    add   $56, %r14

    # compute f(0) -> FB
    COMPUTE_F %r14
    movsd %xmm0, 8(%rsp)
    add   $56, %r14

    # compute f(1) -> FC
    COMPUTE_F %r14
    movsd %xmm0, 16(%rsp)
    add   $56, %r14

    xor   %r13, %r13         # i = 0

.Lloop:
    cmp   %r15, %r13
    jge   .Ldone

    movsd 0(%rsp), %xmm0
    minsd 8(%rsp), %xmm0
    minsd 16(%rsp), %xmm0
    movsd %xmm0, (%r12)
    add   $8, %r12

    # shift window: FA = FB, FB = FC
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 0(%rsp)
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 8(%rsp)

    # compute new FC = f(i+2) only if (i+1) < n, i.e. there's a next iteration
    lea   1(%r13), %rax
    cmp   %r15, %rax
    jge   .Lskip_newFC

    COMPUTE_F %r14
    movsd %xmm0, 16(%rsp)
    add   $56, %r14

.Lskip_newFC:
    inc   %r13
    jmp   .Lloop

.Ldone:
    add  $32, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

.size spark_flattening, .-spark_flattening
