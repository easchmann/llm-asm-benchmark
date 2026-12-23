    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

# ---------------- flattening helper for one j (offset D bytes from cell c) ----
.macro FLATJ D
    movsd   \D+88(%r9), %xmm0
    subsd   \D-24(%r9), %xmm0
    andpd   .LABSMASK(%rip), %xmm0          # d1
    movsd   \D+144(%r9), %xmm1
    subsd   \D-80(%r9), %xmm1
    andpd   .LABSMASK(%rip), %xmm1          # d2
    maxsd   .LC1EM99(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2                    # beta
    movsd   \D+40(%r9), %xmm3
    mulsd   \D+32(%r9), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4                    # z
    movsd   .LC085(%rip), %xmm5
    subsd   %xmm2, %xmm5
    divsd   .LCD1(%rip), %xmm5
    minsd   .LONE(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5                    # g
    movsd   \D+64(%r9), %xmm6
    ucomisd \D-48(%r9), %xmm6
    jae     1f
    movsd   .LC075(%rip), %xmm7
    subsd   %xmm4, %xmm7
    divsd   .LHALF(%rip), %xmm7
    minsd   .LONE(%rip), %xmm7
    maxsd   %xmm7, %xmm5
    jmp     2f
1:
    movsd   .LONE(%rip), %xmm5
2:
    minsd   %xmm5, %xmm15
.endm

# ---------------- side quantities: state at B(%rsp), U at B+56, F at B+96 ----
.macro SIDE B, CS
    movsd   \B(%rsp), %xmm0
    movsd   \B+8(%rsp), %xmm1
    movsd   \B+16(%rsp), %xmm2
    movsd   \B+24(%rsp), %xmm3
    movsd   \B+32(%rsp), %xmm4
    movsd   \B+40(%rsp), %xmm5
    mulsd   %xmm4, %xmm5
    divsd   %xmm0, %xmm5
    sqrtsd  %xmm5, %xmm5
    movsd   %xmm5, \CS(%rsp)
    movapd  %xmm1, %xmm5
    mulsd   %xmm1, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .LHALF(%rip), %xmm6
    mulsd   %xmm0, %xmm6
    mulsd   %xmm6, %xmm5
    addsd   \B+48(%rsp), %xmm5              # E
    movsd   %xmm0, \B+56(%rsp)
    movapd  %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, \B+64(%rsp)
    movapd  %xmm0, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, \B+72(%rsp)
    movapd  %xmm0, %xmm8
    mulsd   %xmm3, %xmm8
    movsd   %xmm8, \B+80(%rsp)
    movsd   %xmm5, \B+88(%rsp)
    movsd   %xmm6, \B+96(%rsp)
    movapd  %xmm6, %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm4, %xmm9
    movsd   %xmm9, \B+104(%rsp)
    movapd  %xmm6, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, \B+112(%rsp)
    movapd  %xmm6, %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, \B+120(%rsp)
    movapd  %xmm5, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, \B+128(%rsp)
.endm

# ---------------- conserved vector of raw cell at O(%r9) ----
.macro CONS O, R0, R1, R2, R3, R4
    movsd   \O(%r9), \R0
    movsd   \O+8(%r9), %xmm10
    movsd   \O+16(%r9), %xmm11
    movsd   \O+24(%r9), %xmm12
    movapd  \R0, \R1
    mulsd   %xmm10, \R1
    movapd  \R0, \R2
    mulsd   %xmm11, \R2
    movapd  \R0, \R3
    mulsd   %xmm12, \R3
    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm10
    movapd  \R0, \R4
    mulsd   .LHALF(%rip), \R4
    mulsd   %xmm10, \R4
    addsd   \O+48(%r9), \R4
.endm

# Stack layout (rsp relative):
#  0 tiny, 8 smalldens, 16 smallpres, 24 cvisc, 32 flat, 40 13/12
#  64  L state (prev right), 120 UL, 160 FL
#  208 R state (cur left),   264 UR, 304 FR
#  352 current right state
#  416 F (5)
#  464 SL, 472 SR, 496 cL, 504 cR

spark_faceflux:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $520, %rsp

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   .LC13(%rip), %xmm0
    divsd   .LC12(%rip), %xmm0
    movsd   %xmm0, 40(%rsp)

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8, %rbx
    movq    $-1, %rbp

.Lcell:
    leaq    4(%rbp), %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %r9

    # ---- flattening ----
    movsd   .LONE(%rip), %xmm15
    FLATJ   -56
    FLATJ   0
    FLATJ   56
    movsd   %xmm15, 32(%rsp)

    # ---- face states ----
    xorl    %ecx, %ecx
.Lvar:
    leaq    (%r9,%rcx), %r10
    movsd   -112(%r10), %xmm0
    movsd   -56(%r10), %xmm1
    movsd   (%r10), %xmm2
    movsd   56(%r10), %xmm3
    movsd   112(%r10), %xmm4

    # b1
    movapd  %xmm1, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   40(%rsp), %xmm6
    movapd  %xmm1, %xmm7
    mulsd   .LC4(%rip), %xmm7
    movapd  %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    movapd  %xmm2, %xmm9
    mulsd   .LC3(%rip), %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LCQ(%rip), %xmm8
    movapd  %xmm6, %xmm10
    addsd   %xmm8, %xmm10
    # b2
    movapd  %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   40(%rsp), %xmm6
    movapd  %xmm1, %xmm8
    subsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LCQ(%rip), %xmm8
    movapd  %xmm6, %xmm11
    addsd   %xmm8, %xmm11
    # b3
    movapd  %xmm3, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   40(%rsp), %xmm6
    movapd  %xmm2, %xmm8
    mulsd   .LC3(%rip), %xmm8
    movapd  %xmm3, %xmm7
    mulsd   .LC4(%rip), %xmm7
    subsd   %xmm7, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LCQ(%rip), %xmm8
    movapd  %xmm6, %xmm12
    addsd   %xmm8, %xmm12
    # tau
    movapd  %xmm10, %xmm13
    subsd   %xmm12, %xmm13
    andpd   .LABSMASK(%rip), %xmm13
    # c1..c3
    addsd   .LCEPS(%rip), %xmm10
    movapd  %xmm13, %xmm5
    divsd   %xmm10, %xmm5
    addsd   .LONE(%rip), %xmm5
    movapd  %xmm5, %xmm10
    addsd   .LCEPS(%rip), %xmm11
    movapd  %xmm13, %xmm5
    divsd   %xmm11, %xmm5
    addsd   .LONE(%rip), %xmm5
    movapd  %xmm5, %xmm11
    addsd   .LCEPS(%rip), %xmm12
    movapd  %xmm13, %xmm5
    divsd   %xmm12, %xmm5
    addsd   .LONE(%rip), %xmm5
    movapd  %xmm5, %xmm12

    # right weights
    movsd   .LC01(%rip), %xmm5
    mulsd   %xmm10, %xmm5
    movsd   .LC06(%rip), %xmm6
    mulsd   %xmm11, %xmm6
    movsd   .LC03(%rip), %xmm7
    mulsd   %xmm12, %xmm7
    movapd  %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    divsd   %xmm8, %xmm5
    divsd   %xmm8, %xmm6
    divsd   %xmm8, %xmm7
    # r
    movapd  %xmm0, %xmm9
    addsd   %xmm9, %xmm9
    movapd  %xmm1, %xmm8
    mulsd   .LC7(%rip), %xmm8
    subsd   %xmm8, %xmm9
    movapd  %xmm2, %xmm8
    mulsd   .LC11(%rip), %xmm8
    addsd   %xmm8, %xmm9
    mulsd   %xmm5, %xmm9
    divsd   .LC6(%rip), %xmm9
    movapd  %xmm9, %xmm14
    movapd  %xmm2, %xmm9
    mulsd   .LC5(%rip), %xmm9
    subsd   %xmm1, %xmm9
    movapd  %xmm3, %xmm8
    addsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm9
    mulsd   %xmm6, %xmm9
    divsd   .LC6(%rip), %xmm9
    addsd   %xmm9, %xmm14
    movapd  %xmm2, %xmm9
    addsd   %xmm9, %xmm9
    movapd  %xmm3, %xmm8
    mulsd   .LC5(%rip), %xmm8
    addsd   %xmm8, %xmm9
    subsd   %xmm4, %xmm9
    mulsd   %xmm7, %xmm9
    divsd   .LC6(%rip), %xmm9
    addsd   %xmm9, %xmm14

    # left weights
    movsd   .LC03(%rip), %xmm5
    mulsd   %xmm10, %xmm5
    movsd   .LC06(%rip), %xmm6
    mulsd   %xmm11, %xmm6
    movsd   .LC01(%rip), %xmm7
    mulsd   %xmm12, %xmm7
    movapd  %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    divsd   %xmm8, %xmm5
    divsd   %xmm8, %xmm6
    divsd   %xmm8, %xmm7
    # l
    movapd  %xmm1, %xmm9
    mulsd   .LC5(%rip), %xmm9
    subsd   %xmm0, %xmm9
    movapd  %xmm2, %xmm8
    addsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm9
    mulsd   %xmm5, %xmm9
    divsd   .LC6(%rip), %xmm9
    movapd  %xmm9, %xmm15
    movapd  %xmm1, %xmm9
    addsd   %xmm9, %xmm9
    movapd  %xmm2, %xmm8
    mulsd   .LC5(%rip), %xmm8
    addsd   %xmm8, %xmm9
    subsd   %xmm3, %xmm9
    mulsd   %xmm6, %xmm9
    divsd   .LC6(%rip), %xmm9
    addsd   %xmm9, %xmm15
    movapd  %xmm2, %xmm9
    mulsd   .LC11(%rip), %xmm9
    movapd  %xmm3, %xmm8
    mulsd   .LC7(%rip), %xmm8
    subsd   %xmm8, %xmm9
    movapd  %xmm4, %xmm8
    addsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm9
    mulsd   %xmm7, %xmm9
    divsd   .LC6(%rip), %xmm9
    addsd   %xmm9, %xmm15

    # flatten
    movsd   32(%rsp), %xmm13
    movsd   .LONE(%rip), %xmm12
    subsd   %xmm13, %xmm12
    movapd  %xmm12, %xmm11
    mulsd   %xmm2, %xmm11
    mulsd   %xmm13, %xmm14
    addsd   %xmm11, %xmm14
    mulsd   %xmm13, %xmm15
    addsd   %xmm11, %xmm15
    movapd  %xmm14, %xmm9
    subsd   %xmm2, %xmm9
    movapd  %xmm2, %xmm8
    subsd   %xmm15, %xmm8
    mulsd   %xmm8, %xmm9
    xorpd   %xmm8, %xmm8
    ucomisd %xmm8, %xmm9
    ja      3f
    movapd  %xmm2, %xmm14
    movapd  %xmm2, %xmm15
3:
    movsd   %xmm14, 352(%rsp,%rcx)
    movsd   %xmm15, 208(%rsp,%rcx)
    addq    $8, %rcx
    cmpq    $56, %rcx
    jne     .Lvar

    # floors
    movsd   8(%rsp), %xmm0
    movsd   208(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 208(%rsp)
    movsd   352(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 352(%rsp)
    movsd   16(%rsp), %xmm0
    movsd   240(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 240(%rsp)
    movsd   384(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 384(%rsp)

    testq   %rbp, %rbp
    js      .Lcopy

    # ---- Riemann flux for face f = c ----
    movsd   0(%rsp), %xmm7
    xorpd   %xmm6, %xmm6
    movsd   64(%rsp), %xmm0
    ucomisd %xmm6, %xmm0
    jbe     4f
    ucomisd %xmm7, %xmm0
    jb      .Lzero
4:  movsd   208(%rsp), %xmm0
    ucomisd %xmm6, %xmm0
    jbe     4f
    ucomisd %xmm7, %xmm0
    jb      .Lzero
4:  movsd   96(%rsp), %xmm0
    ucomisd %xmm6, %xmm0
    jbe     4f
    ucomisd %xmm7, %xmm0
    jb      .Lzero
4:  movsd   240(%rsp), %xmm0
    ucomisd %xmm6, %xmm0
    jbe     4f
    ucomisd %xmm7, %xmm0
    jb      .Lzero
4:
    SIDE    64, 496
    SIDE    208, 504

    movsd   72(%rsp), %xmm0
    movsd   216(%rsp), %xmm1
    movsd   496(%rsp), %xmm2
    movsd   504(%rsp), %xmm3
    movapd  %xmm0, %xmm4
    subsd   %xmm2, %xmm4
    movapd  %xmm1, %xmm5
    subsd   %xmm3, %xmm5
    minsd   %xmm5, %xmm4                    # SL
    movapd  %xmm0, %xmm6
    addsd   %xmm2, %xmm6
    movapd  %xmm1, %xmm7
    addsd   %xmm3, %xmm7
    maxsd   %xmm7, %xmm6                    # SR
    movsd   %xmm4, 464(%rsp)
    movsd   %xmm6, 472(%rsp)

    testq   %r15, %r15
    jz      .Lhllc
    cmpq    $0, (%r14,%rbp,8)
    jne     .Lhll
    cmpq    $0, 8(%r14,%rbp,8)
    je      .Lhllc
.Lhll:
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm4
    ja      .LuseFL
    ucomisd %xmm7, %xmm6
    jb      .LuseFR
    movapd  %xmm6, %xmm8
    subsd   %xmm4, %xmm8                    # SR-SL
    movapd  %xmm6, %xmm9
    mulsd   %xmm4, %xmm9                    # SR*SL
    xorl    %eax, %eax
5:
    movsd   160(%rsp,%rax), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   304(%rsp,%rax), %xmm1
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm0
    movsd   264(%rsp,%rax), %xmm1
    subsd   120(%rsp,%rax), %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm8, %xmm0
    movsd   %xmm0, 416(%rsp,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jne     5b
    jmp     .Lvisc

.Lhllc:
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm4
    jae     .LuseFL
    movsd   208(%rsp), %xmm8                # rhoR
    movsd   216(%rsp), %xmm1                # uR
    movsd   64(%rsp), %xmm10                # rhoL
    movsd   72(%rsp), %xmm0                 # uL
    movapd  %xmm6, %xmm2
    subsd   %xmm1, %xmm2                    # SR-uR
    movapd  %xmm4, %xmm3
    subsd   %xmm0, %xmm3                    # SL-uL
    movapd  %xmm8, %xmm5
    mulsd   %xmm1, %xmm5
    mulsd   %xmm2, %xmm5
    movapd  %xmm10, %xmm9
    mulsd   %xmm0, %xmm9
    mulsd   %xmm3, %xmm9
    subsd   %xmm9, %xmm5
    addsd   96(%rsp), %xmm5
    subsd   240(%rsp), %xmm5
    movapd  %xmm8, %xmm11
    mulsd   %xmm2, %xmm11
    movapd  %xmm10, %xmm12
    mulsd   %xmm3, %xmm12
    movapd  %xmm11, %xmm13
    subsd   %xmm12, %xmm13
    divsd   %xmm13, %xmm5                   # qs
    movapd  %xmm5, %xmm14
    subsd   %xmm0, %xmm14
    mulsd   %xmm12, %xmm14
    addsd   96(%rsp), %xmm14                # ps
    ucomisd %xmm7, %xmm5
    jae     .LKL
    ucomisd %xmm7, %xmm6
    jb      .LuseFR
    leaq    208(%rsp), %rax
    movapd  %xmm6, %xmm15
    jmp     .Lstar
.LKL:
    leaq    64(%rsp), %rax
    movapd  %xmm4, %xmm15
.Lstar:
    movapd  %xmm15, %xmm13
    subsd   %xmm5, %xmm13                   # d
    movsd   8(%rax), %xmm1                  # uK
    movapd  %xmm15, %xmm2
    subsd   %xmm1, %xmm2                    # S-uK
    movsd   (%rax), %xmm0                   # rhoK
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    divsd   %xmm13, %xmm3                   # Us0
    movapd  %xmm3, %xmm8
    mulsd   %xmm5, %xmm8                    # Us1
    movapd  %xmm0, %xmm9
    mulsd   16(%rax), %xmm9
    mulsd   %xmm2, %xmm9
    divsd   %xmm13, %xmm9                   # Us2
    movapd  %xmm0, %xmm10
    mulsd   24(%rax), %xmm10
    mulsd   %xmm2, %xmm10
    divsd   %xmm13, %xmm10                  # Us3
    movsd   88(%rax), %xmm11
    mulsd   %xmm2, %xmm11
    divsd   %xmm13, %xmm11
    movapd  %xmm14, %xmm12
    mulsd   %xmm5, %xmm12
    movsd   32(%rax), %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm12
    divsd   %xmm13, %xmm12
    addsd   %xmm12, %xmm11                  # Us4
    subsd   56(%rax), %xmm3
    mulsd   %xmm15, %xmm3
    addsd   96(%rax), %xmm3
    movsd   %xmm3, 416(%rsp)
    subsd   64(%rax), %xmm8
    mulsd   %xmm15, %xmm8
    addsd   104(%rax), %xmm8
    movsd   %xmm8, 424(%rsp)
    subsd   72(%rax), %xmm9
    mulsd   %xmm15, %xmm9
    addsd   112(%rax), %xmm9
    movsd   %xmm9, 432(%rsp)
    subsd   80(%rax), %xmm10
    mulsd   %xmm15, %xmm10
    addsd   120(%rax), %xmm10
    movsd   %xmm10, 440(%rsp)
    subsd   88(%rax), %xmm11
    mulsd   %xmm15, %xmm11
    addsd   128(%rax), %xmm11
    movsd   %xmm11, 448(%rsp)
    jmp     .Lvisc

.LuseFL:
    movupd  160(%rsp), %xmm0
    movupd  %xmm0, 416(%rsp)
    movupd  176(%rsp), %xmm0
    movupd  %xmm0, 432(%rsp)
    movsd   192(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)
    jmp     .Lvisc
.LuseFR:
    movupd  304(%rsp), %xmm0
    movupd  %xmm0, 416(%rsp)
    movupd  320(%rsp), %xmm0
    movupd  %xmm0, 432(%rsp)
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)
    jmp     .Lvisc
.Lzero:
    xorpd   %xmm0, %xmm0
    movupd  %xmm0, 416(%rsp)
    movupd  %xmm0, 432(%rsp)
    movsd   %xmm0, 448(%rsp)

.Lvisc:
    movsd   -48(%r9), %xmm0
    subsd   8(%r9), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   24(%rsp), %xmm0                 # nu
    CONS    -56, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5
    CONS    0, %xmm6, %xmm7, %xmm8, %xmm9, %xmm13
    subsd   %xmm6, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   416(%rsp), %xmm1
    movsd   %xmm1, (%rbx)
    subsd   %xmm7, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   424(%rsp), %xmm2
    movsd   %xmm2, 8(%rbx)
    subsd   %xmm8, %xmm3
    mulsd   %xmm0, %xmm3
    addsd   432(%rsp), %xmm3
    movsd   %xmm3, 16(%rbx)
    subsd   %xmm9, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   440(%rsp), %xmm4
    movsd   %xmm4, 24(%rbx)
    subsd   %xmm13, %xmm5
    mulsd   %xmm0, %xmm5
    addsd   448(%rsp), %xmm5
    movsd   %xmm5, 32(%rbx)
    addq    $40, %rbx

.Lcopy:
    movupd  352(%rsp), %xmm0
    movupd  %xmm0, 64(%rsp)
    movupd  368(%rsp), %xmm0
    movupd  %xmm0, 80(%rsp)
    movupd  384(%rsp), %xmm0
    movupd  %xmm0, 96(%rsp)
    movsd   400(%rsp), %xmm0
    movsd   %xmm0, 112(%rsp)

    incq    %rbp
    cmpq    %r12, %rbp
    jle     .Lcell

    addq    $520, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.LABSMASK:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.LONE:    .double 1.0
.LHALF:   .double 0.5
.LCQ:     .double 0.25
.LC3:     .double 3.0
.LC4:     .double 4.0
.LC5:     .double 5.0
.LC6:     .double 6.0
.LC7:     .double 7.0
.LC11:    .double 11.0
.LC12:    .double 12.0
.LC13:    .double 13.0
.LC01:    .double 0.1
.LC06:    .double 0.6
.LC03:    .double 0.3
.LCEPS:   .double 1e-36
.LC1EM99: .double 1e-99
.LC085:   .double 0.85
.LC075:   .double 0.75
.LCD1:    .quad 0x3FB9999999999998
    .section .note.GNU-stack,"",@progbits
