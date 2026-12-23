    .section .rodata
    .balign 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .balign 8
c_eta:
    .double 1e-99
c_085:
    .double 0.85
c_010:
    .double 0.10
c_075:
    .double 0.75
c_050:
    .double 0.50
c_1:
    .double 1.0
c_0:
    .double 0.0

    .text
    .globl spark_flattening
    .type spark_flattening,@function
spark_flattening:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12        # n
    mov  %rsi, %r13        # q
    mov  %rdx, %r14        # flat

    # allocate buffer of (n+2) doubles for f_j, j = -1 .. n
    mov  %r12, %rax
    add  $2, %rax
    shl  $3, %rax
    add  $15, %rax
    and  $-16, %rax
    mov  %rax, %r8         # remember size to free later
    sub  %rax, %rsp
    mov  %rsp, %rbx        # fbuf base

    movsd c_eta(%rip), %xmm8
    movsd c_085(%rip), %xmm9
    movsd c_010(%rip), %xmm10
    movsd c_075(%rip), %xmm11
    movsd c_050(%rip), %xmm12
    movsd c_1(%rip),   %xmm13
    movsd c_0(%rip),   %xmm14
    movaps abs_mask(%rip), %xmm6

    # loop1: compute f_j for j = -1 .. n  (cell index k = j+3, k = 2 .. n+3)
    lea  112(%r13), %rcx    # base = q + 56*2  (k = 2)
    mov  %rbx, %r15         # write pointer into fbuf
    mov  %r12, %r10
    add  $2, %r10           # iterations = n+2

.Lloop1:
    movsd -80(%rcx), %xmm0   # p_{j-2}
    movsd -24(%rcx), %xmm1   # p_{j-1}
    movsd  32(%rcx), %xmm2   # p_j
    movsd  88(%rcx), %xmm3   # p_{j+1}
    movsd 144(%rcx), %xmm4   # p_{j+2}

    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5        # p_{j+1} - p_{j-1}
    andpd %xmm6, %xmm5        # Delta_p

    subsd %xmm0, %xmm4        # p_{j+2} - p_{j-2}
    andpd %xmm6, %xmm4        # |p_{j+2}-p_{j-2}|
    maxsd %xmm8, %xmm4        # denom = max(eta, |..|)

    movsd %xmm5, %xmm0
    divsd %xmm4, %xmm0        # b_j

    movsd %xmm9, %xmm1
    subsd %xmm0, %xmm1        # 0.85 - b_j
    divsd %xmm10, %xmm1       # /0.10
    minsd %xmm13, %xmm1
    maxsd %xmm14, %xmm1       # a_j

    movsd 40(%rcx), %xmm3     # gamma_j
    mulsd %xmm2, %xmm3        # gamma_j * p_j
    movsd %xmm5, %xmm0        # Delta_p
    divsd %xmm3, %xmm0        # Z_j

    movsd %xmm11, %xmm2
    subsd %xmm0, %xmm2        # 0.75 - Z_j
    divsd %xmm12, %xmm2       # /0.50
    minsd %xmm13, %xmm2
    maxsd %xmm1, %xmm2        # f_candidate = max(a_j, .)

    movsd -48(%rcx), %xmm3    # u_{j-1}
    movsd  64(%rcx), %xmm4    # u_{j+1}
    comisd %xmm3, %xmm4       # compare u_{j+1} vs u_{j-1}
    jb .Lkeep
    movsd %xmm13, %xmm2        # f_j = 1.0
.Lkeep:
    movsd %xmm2, (%r15)
    add  $8, %r15
    add  $56, %rcx
    dec  %r10
    jnz  .Lloop1

    # loop2: flat[i] = min(fbuf[i], fbuf[i+1], fbuf[i+2])
    mov  %rbx, %rax
    mov  %r14, %rdx
    mov  %r12, %r9
.Lloop2:
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    movsd %xmm0, (%rdx)
    add  $8, %rax
    add  $8, %rdx
    dec  %r9
    jnz  .Lloop2

    add  %r8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size spark_flattening, .-spark_flattening
