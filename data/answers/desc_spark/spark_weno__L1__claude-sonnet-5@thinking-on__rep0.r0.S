# spark_weno.S
# void spark_weno(long n, const double *q, const double *flat,
#                  double smalldens, double smallpres,
#                  double *qm, double *qp)
#
# SysV AMD64 calling convention:
#   rdi = n
#   rsi = q
#   rdx = flat
#   xmm0 = smalldens
#   xmm1 = smallpres
#   rcx = qm
#   r8  = qp

    .text
    .globl spark_weno
    .type spark_weno,@function
spark_weno:
    push    %rbx
    push    %r12
    push    %r13
    push    %r15

    movsd   %xmm0, %xmm13          # smalldens (pinned)
    movsd   %xmm1, %xmm14          # smallpres (pinned)
    movabs  $0x7fffffffffffffff, %rax
    movq    %rax, %xmm15           # abs mask (pinned)

    xor     %r9, %r9               # i = 0
.Louter:
    cmp     %rdi, %r9
    jge     .Louter_done

    mov     %r9, %rax
    imul    $56, %rax
    lea     112(%rsi,%rax,1), %rbx # rbx -> address of s2 (v=0) for cell i
    lea     (%rcx,%rax,1), %r12    # qm row base
    lea     (%r8,%rax,1), %r13     # qp row base

    xor     %r10, %r10             # v = 0
.Linner:
    cmp     $7, %r10
    jge     .Linner_done

    lea     (%rbx,%r10,8), %r15    # r15 -> address of s2 (variable v) for cell i

    # ---------------- b1 ----------------
    movsd   -56(%r15), %xmm1
    addsd   %xmm1, %xmm1
    movsd   -112(%r15), %xmm0
    subsd   %xmm1, %xmm0
    movsd   0(%r15), %xmm2
    addsd   %xmm2, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   cst_13_12(%rip), %xmm0

    movsd   -56(%r15), %xmm1
    mulsd   cst_4(%rip), %xmm1
    movsd   -112(%r15), %xmm3
    subsd   %xmm1, %xmm3
    movsd   0(%r15), %xmm4
    mulsd   cst_3(%rip), %xmm4
    addsd   %xmm4, %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   cst_1_4(%rip), %xmm3
    addsd   %xmm3, %xmm0           # b1 -> xmm0

    # ---------------- b2 ----------------
    movsd   0(%r15), %xmm2
    addsd   %xmm2, %xmm2
    movsd   -56(%r15), %xmm1
    subsd   %xmm2, %xmm1
    movsd   56(%r15), %xmm3
    addsd   %xmm3, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   cst_13_12(%rip), %xmm1

    movsd   -56(%r15), %xmm2
    movsd   56(%r15), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   cst_1_4(%rip), %xmm2
    addsd   %xmm2, %xmm1           # b2 -> xmm1

    # ---------------- b3 ----------------
    movsd   56(%r15), %xmm3
    addsd   %xmm3, %xmm3
    movsd   0(%r15), %xmm2
    subsd   %xmm3, %xmm2
    movsd   112(%r15), %xmm4
    addsd   %xmm4, %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   cst_13_12(%rip), %xmm2

    movsd   0(%r15), %xmm3
    mulsd   cst_3(%rip), %xmm3
    movsd   56(%r15), %xmm4
    mulsd   cst_4(%rip), %xmm4
    subsd   %xmm4, %xmm3
    movsd   112(%r15), %xmm4
    addsd   %xmm4, %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   cst_1_4(%rip), %xmm3
    addsd   %xmm3, %xmm2           # b3 -> xmm2

    # ---------------- tau = |b1-b3| ----------------
    movsd   %xmm0, %xmm3
    subsd   %xmm2, %xmm3
    andpd   %xmm15, %xmm3          # tau -> xmm3

    # ---------------- c1,c2,c3 ----------------
    movsd   %xmm0, %xmm4
    addsd   cst_eps(%rip), %xmm4
    movsd   %xmm3, %xmm5
    divsd   %xmm4, %xmm5
    movsd   cst_1(%rip), %xmm4
    addsd   %xmm5, %xmm4           # c1 -> xmm4

    movsd   %xmm1, %xmm5
    addsd   cst_eps(%rip), %xmm5
    movsd   %xmm3, %xmm6
    divsd   %xmm5, %xmm6
    movsd   cst_1(%rip), %xmm5
    addsd   %xmm6, %xmm5           # c2 -> xmm5

    movsd   %xmm2, %xmm6
    addsd   cst_eps(%rip), %xmm6
    movsd   %xmm3, %xmm7
    divsd   %xmm6, %xmm7
    movsd   cst_1(%rip), %xmm6
    addsd   %xmm7, %xmm6           # c3 -> xmm6

    # ---------------- right-face weights ----------------
    movsd   %xmm4, %xmm0
    mulsd   cst_d1r(%rip), %xmm0
    movsd   %xmm5, %xmm1
    mulsd   cst_d2r(%rip), %xmm1
    movsd   %xmm6, %xmm2
    mulsd   cst_d3r(%rip), %xmm2
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    divsd   %xmm3, %xmm0           # w1
    divsd   %xmm3, %xmm1           # w2
    divsd   %xmm3, %xmm2           # w3

    movsd   -112(%r15), %xmm7
    mulsd   cst_2(%rip), %xmm7
    movsd   -56(%r15), %xmm8
    mulsd   cst_7(%rip), %xmm8
    subsd   %xmm8, %xmm7
    movsd   0(%r15), %xmm8
    mulsd   cst_11(%rip), %xmm8
    addsd   %xmm8, %xmm7           # termA

    movsd   0(%r15), %xmm8
    mulsd   cst_5(%rip), %xmm8
    movsd   -56(%r15), %xmm9
    subsd   %xmm9, %xmm8
    movsd   56(%r15), %xmm9
    mulsd   cst_2(%rip), %xmm9
    addsd   %xmm9, %xmm8           # termB

    movsd   0(%r15), %xmm9
    mulsd   cst_2(%rip), %xmm9
    movsd   56(%r15), %xmm10
    mulsd   cst_5(%rip), %xmm10
    addsd   %xmm10, %xmm9
    movsd   112(%r15), %xmm10
    subsd   %xmm10, %xmm9          # termC

    mulsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm8
    mulsd   %xmm2, %xmm9
    addsd   %xmm8, %xmm7
    addsd   %xmm9, %xmm7
    divsd   cst_6(%rip), %xmm7
    movsd   %xmm7, %xmm11          # r_weno

    # ---------------- left-face weights ----------------
    movsd   %xmm4, %xmm0
    mulsd   cst_d1l(%rip), %xmm0
    movsd   %xmm5, %xmm1
    mulsd   cst_d2l(%rip), %xmm1
    movsd   %xmm6, %xmm2
    mulsd   cst_d3l(%rip), %xmm2
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    divsd   %xmm3, %xmm0           # w1
    divsd   %xmm3, %xmm1           # w2
    divsd   %xmm3, %xmm2           # w3

    movsd   -56(%r15), %xmm7
    mulsd   cst_5(%rip), %xmm7
    movsd   -112(%r15), %xmm8
    subsd   %xmm8, %xmm7
    movsd   0(%r15), %xmm8
    mulsd   cst_2(%rip), %xmm8
    addsd   %xmm8, %xmm7           # termA'

    movsd   -56(%r15), %xmm8
    mulsd   cst_2(%rip), %xmm8
    movsd   0(%r15), %xmm9
    mulsd   cst_5(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   56(%r15), %xmm9
    subsd   %xmm9, %xmm8           # termB'

    movsd   0(%r15), %xmm9
    mulsd   cst_11(%rip), %xmm9
    movsd   56(%r15), %xmm10
    mulsd   cst_7(%rip), %xmm10
    subsd   %xmm10, %xmm9
    movsd   112(%r15), %xmm10
    mulsd   cst_2(%rip), %xmm10
    addsd   %xmm10, %xmm9          # termC'

    mulsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm8
    mulsd   %xmm2, %xmm9
    addsd   %xmm8, %xmm7
    addsd   %xmm9, %xmm7
    divsd   cst_6(%rip), %xmm7
    movsd   %xmm7, %xmm12          # l_weno

    # ---------------- blend with flatness ----------------
    movsd   (%rdx,%r9,8), %xmm0    # f = flat[i]
    movsd   0(%r15), %xmm1         # s2

    movsd   %xmm11, %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2           # r

    movsd   %xmm12, %xmm3
    subsd   %xmm1, %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3           # l

    movsd   %xmm2, %xmm4
    subsd   %xmm1, %xmm4           # r - s2
    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5           # s2 - l
    mulsd   %xmm5, %xmm4           # product
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm4           # compare product to 0.0
    ja      .Lno_clamp
    movsd   %xmm1, %xmm2
    movsd   %xmm1, %xmm3
.Lno_clamp:

    cmp     $0, %r10
    je      .Lcd
    cmp     $4, %r10
    je      .Lcp
    jmp     .Lstore
.Lcd:
    maxsd   %xmm13, %xmm2
    maxsd   %xmm13, %xmm3
    jmp     .Lstore
.Lcp:
    maxsd   %xmm14, %xmm2
    maxsd   %xmm14, %xmm3
.Lstore:
    movsd   %xmm2, (%r13,%r10,8)   # qp[7*i+v] = r
    movsd   %xmm3, (%r12,%r10,8)   # qm[7*i+v] = l

    inc     %r10
    jmp     .Linner
.Linner_done:
    inc     %r9
    jmp     .Louter
.Louter_done:
    pop     %r15
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size spark_weno, . - spark_weno

    .section .rodata
    .align 8
cst_13_12: .double 1.0833333333333333
cst_1_4:   .double 0.25
cst_eps:   .double 1e-36
cst_1:     .double 1.0
cst_2:     .double 2.0
cst_3:     .double 3.0
cst_4:     .double 4.0
cst_5:     .double 5.0
cst_7:     .double 7.0
cst_11:    .double 11.0
cst_6:     .double 6.0
cst_d1r:   .double 0.1
cst_d2r:   .double 0.6
cst_d3r:   .double 0.3
cst_d1l:   .double 0.3
cst_d2l:   .double 0.6
cst_d3l:   .double 0.1
