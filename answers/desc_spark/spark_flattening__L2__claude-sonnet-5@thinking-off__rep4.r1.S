.text
.globl spark_flattening
.type spark_flattening,@function

# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
#
# Cell layout: 7 doubles per cell: idx0=rho idx1=u idx2=v idx3=w idx4=p idx5=gamma idx6=e
# pointer to cell index k (k from -3 to n+2): q + 56*(k+3)
#
# f_j formula:
#   dp = abs(p(j+1) - p(j-1))
#   b  = dp / max(eta, abs(p(j+2) - p(j-2)))
#   Z  = dp / (gamma_j * p_j)
#   a  = clamp01((0.85 - b) / 0.10)
#   if u(j+1) < u(j-1):
#       f = max(a, clamp01((0.75 - Z) / 0.50))
#   else:
#       f = 1.0
#
# flat_i = min(f(i-1), f(i), f(i+1))

spark_flattening:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub $8, %rsp        # keep stack 16-aligned

    test %rdi, %rdi
    jle .Lret

    mov %rdi, %r12       # r12 = n
    mov %rsi, %r13       # r13 = q  (base pointer, used throughout)
    mov %rdx, %r14       # r14 = flat

    # Compute f(-1) -> xmm14 ; f(0) -> xmm15 ; then slide.
    mov $-1, %rbp
    call .Lcompute_f
    movapd %xmm0, %xmm14

    xor %rbp, %rbp
    call .Lcompute_f
    movapd %xmm0, %xmm15

    xor %rbx, %rbx       # i = 0

.Lloop_i:
    cmp %r12, %rbx
    jge .Lret

    lea 1(%rbx), %rbp
    call .Lcompute_f     # xmm0 = f(i+1)

    movapd %xmm14, %xmm1
    minsd  %xmm15, %xmm1
    minsd  %xmm0,  %xmm1

    movsd %xmm1, (%r14,%rbx,8)

    movapd %xmm15, %xmm14
    movapd %xmm0,  %xmm15

    inc %rbx
    jmp .Lloop_i

.Lret:
    add $8, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# ------------------------------------------------------------------
# .Lcompute_f: compute f_j for j given in %rbp (signed 64-bit index)
# Input registers preserved: r12,r13,r14,rbx,rbp (rbp used as input, preserved)
# Uses r13 as base pointer to q.
# Returns result in xmm0.
# Clobbers: rax, rcx, rdx, xmm0-xmm7, xmm9-xmm13 (scratch), r15 (scratch)
# Does NOT clobber: r12,r13,r14,rbx,rbp,xmm14,xmm15
# ------------------------------------------------------------------
.Lcompute_f:
    # pointer for index (rbp + offset): r13 + 56*(rbp+offset+3)
    # We'll compute each needed pointer via: rax = rbp+offset+3 ; rax = rax*56 ; ptr = r13+rax

    # p at j-2
    lea -2(%rbp), %rax
    add $3, %rax
    imul $56, %rax, %rax
    movsd 32(%r13,%rax,1), %xmm1   # p_jm2

    # p at j-1, u at j-1
    lea -1(%rbp), %rax
    add $3, %rax
    imul $56, %rax, %rax
    movsd 32(%r13,%rax,1), %xmm2   # p_jm1
    movsd 8(%r13,%rax,1),  %xmm6   # u_jm1

    # p at j, gamma at j
    lea 0(%rbp), %rax
    add $3, %rax
    imul $56, %rax, %rax
    movsd 32(%r13,%rax,1), %xmm3   # p_j
    movsd 40(%r13,%rax,1), %xmm7   # gamma_j

    # p at j+1, u at j+1
    lea 1(%rbp), %rax
    add $3, %rax
    imul $56, %rax, %rax
    movsd 32(%r13,%rax,1), %xmm4   # p_jp1
    movsd 8(%r13,%rax,1),  %xmm5   # u_jp1

    # p at j+2
    lea 2(%rbp), %rax
    add $3, %rax
    imul $56, %rax, %rax
    movsd 32(%r13,%rax,1), %xmm9   # p_jp2

    # dp = abs(p_jp1 - p_jm1)
    movsd %xmm4, %xmm0
    subsd %xmm2, %xmm0
    andpd .Labsmask(%rip), %xmm0   # xmm0 = dp

    # diff2 = abs(p_jp2 - p_jm2)
    movsd %xmm9, %xmm10
    subsd %xmm1, %xmm10
    andpd .Labsmask(%rip), %xmm10

    # denom_b = max(eta, diff2)
    movsd .Leta(%rip), %xmm11
    maxsd %xmm10, %xmm11

    # b = dp / denom_b
    movsd %xmm0, %xmm12
    divsd %xmm11, %xmm12

    # Z = dp / (gamma_j * p_j)
    movsd %xmm7, %xmm13
    mulsd %xmm3, %xmm13
    movsd %xmm0, %xmm1          # reuse xmm1 for dp copy
    divsd %xmm13, %xmm1         # xmm1 = Z

    # a = clamp01((0.85 - b) / 0.10)
    movsd .Lc085(%rip), %xmm2
    subsd %xmm12, %xmm2         # 0.85 - b
    movsd .Lc010(%rip), %xmm3
    divsd %xmm3, %xmm2          # (0.85-b)/0.10
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2
    movsd .Lone(%rip), %xmm3
    minsd %xmm3, %xmm2          # xmm2 = a

    # compare u_jp1 < u_jm1
    comisd %xmm6, %xmm5         # compare u_jp1(xmm5) with u_jm1(xmm6)
    jb .Lf_branch               # if u_jp1 < u_jm1, jump (CF=1 when xmm5<xmm6)

    # else f = 1.0
    movsd .Lone(%rip), %xmm0
    ret

.Lf_branch:
    # g = clamp01((0.75 - Z) / 0.50)
    movsd .Lc075(%rip), %xmm4
    subsd %xmm1, %xmm4          # 0.75 - Z
    movsd .Lc050(%rip), %xmm5
    divsd %xmm5, %xmm4
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm4
    movsd .Lone(%rip), %xmm5
    minsd %xmm5, %xmm4          # xmm4 = g

    # f = max(a, g)
    movsd %xmm2, %xmm0
    maxsd %xmm4, %xmm0
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Leta:   .double 1e-99
.Lc085:  .double 0.85
.Lc075:  .double 0.75
.Lc010:  .double 0.10
.Lc050:  .double 0.50
.Lone:   .double 1.0
