# spark_weno - WENO-Z reconstruction of 7 primitive variables.
# GNU assembler, AT&T syntax, x86-64 System V, SSE2 scalar math only.
#
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)

    .text
    .globl  spark_weno
    .type   spark_weno, @function
    .p2align 4
spark_weno:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $136, %rsp

    # rbx = n, r12 = q, r13 = flat, r14 = qm, r15 = qp
    mov     %rdi, %rbx
    mov     %rsi, %r12
    mov     %rdx, %r13
    mov     %rcx, %r14
    mov     %r8,  %r15
    movsd   %xmm0, (%rsp)          # smalldens
    movsd   %xmm1, 8(%rsp)         # smallpres

    # ---------------- load constants into the stack frame ----------------
    #  0(%rsp): smalldens      8(%rsp): smallpres
    # 16(%rsp): 13/12         24(%rsp): 1/3      32(%rsp): 1/6
    # 40(%rsp): 5/6           48(%rsp): 7/6      56(%rsp): 11/6
    # 64(%rsp): 1/4           72(%rsp): eps      80(%rsp): 0.1
    # 88(%rsp): 0.6           96(%rsp): 0.3     104(%rsp): 1.0
    movsd   .Lc_one(%rip), %xmm0
    movsd   %xmm0, 104(%rsp)
    movsd   .Lc_eps(%rip), %xmm0
    movsd   %xmm0, 72(%rsp)
    movsd   .Lc_g1p(%rip), %xmm0
    movsd   %xmm0, 80(%rsp)
    movsd   .Lc_g2p(%rip), %xmm0
    movsd   %xmm0, 88(%rsp)
    movsd   .Lc_g3p(%rip), %xmm0
    movsd   %xmm0, 96(%rsp)

    mov     $13, %eax
    cvtsi2sd %rax, %xmm1
    mov     $12, %eax
    cvtsi2sd %rax, %xmm2
    divsd   %xmm2, %xmm1           # 13/12
    movsd   %xmm1, 16(%rsp)

    mov     $3, %eax
    cvtsi2sd %rax, %xmm2           # 3.0
    mov     $1, %eax
    cvtsi2sd %rax, %xmm1           # 1.0
    movsd   .Lc_half(%rip), %xmm4

    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3           # 1/3
    movsd   %xmm3, 24(%rsp)
    mulsd   %xmm4, %xmm3           # 1/6 (exact: 1/3 / 2)
    movsd   %xmm3, 32(%rsp)

    mov     $5, %eax
    cvtsi2sd %rax, %xmm3
    divsd   %xmm2, %xmm3           # 5/3
    mulsd   %xmm4, %xmm3           # 5/6
    movsd   %xmm3, 40(%rsp)

    mov     $7, %eax
    cvtsi2sd %rax, %xmm3
    divsd   %xmm2, %xmm3
    mulsd   %xmm4, %xmm3           # 7/6
    movsd   %xmm3, 48(%rsp)

    mov     $11, %eax
    cvtsi2sd %rax, %xmm3
    divsd   %xmm2, %xmm3
    mulsd   %xmm4, %xmm3           # 11/6
    movsd   %xmm3, 56(%rsp)

    movsd   .Lc_025(%rip), %xmm3
    movsd   %xmm3, 64(%rsp)

    # running pointers: rax = q (cell i-2), rcx = qm, rdx = qp (8 bytes/variable)
    mov     %r12, %rax
    mov     %r14, %rcx
    mov     %r15, %rdx
    mov     %rbx, %r8              # cell counter

.Lcellloop:
    movsd   (%r13), %xmm8          # f = flat[i]
    add     $8, %r13
    mov     $7, %r9                # variable counter (v = 7 - r9)

.Lvarloop:
    # xmm0..xmm4 = q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2} (current variable)
    movsd   (%rax), %xmm0
    movsd   56(%rax), %xmm1
    movsd   112(%rax), %xmm2
    movsd   168(%rax), %xmm3
    movsd   224(%rax), %xmm4

    # ---- beta1 = 13/12 (qA-2qB+qC)^2 + 1/4 (qA-4qB+3qC)^2 ----
    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm10
    addsd   %xmm10, %xmm10         # 2 qB
    subsd   %xmm10, %xmm5          # qA - 2qB
    addsd   %xmm2, %xmm5           # d2
    movapd  %xmm1, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm11         # 4 qB
    movapd  %xmm2, %xmm12
    addsd   %xmm12, %xmm12
    addsd   %xmm2, %xmm12          # 3 qC
    movapd  %xmm0, %xmm13
    subsd   %xmm11, %xmm13         # qA - 4qB
    addsd   %xmm12, %xmm13         # s2
    mulsd   %xmm5, %xmm5
    mulsd   %xmm13, %xmm13
    mulsd   16(%rsp), %xmm5
    mulsd   64(%rsp), %xmm13
    addsd   %xmm13, %xmm5          # beta1

    # ---- beta2 = 13/12 (qB-2qC+qD)^2 + 1/4 (qB-qD)^2 ----
    movapd  %xmm1, %xmm10
    addsd   %xmm3, %xmm10
    movapd  %xmm2, %xmm11
    addsd   %xmm11, %xmm11         # 2 qC
    subsd   %xmm11, %xmm10         # d3
    movapd  %xmm1, %xmm11
    subsd   %xmm3, %xmm11          # s3
    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    mulsd   16(%rsp), %xmm10
    mulsd   64(%rsp), %xmm11
    addsd   %xmm11, %xmm10         # beta2

    # ---- beta3 = 13/12 (qC-2qD+qE)^2 + 1/4 (3qC-4qD+qE)^2 ----
    movapd  %xmm2, %xmm11
    addsd   %xmm4, %xmm11
    movapd  %xmm3, %xmm12
    addsd   %xmm12, %xmm12         # 2 qD
    subsd   %xmm12, %xmm11         # d4
    movapd  %xmm2, %xmm12
    addsd   %xmm12, %xmm12
    addsd   %xmm2, %xmm12          # 3 qC
    movapd  %xmm3, %xmm13
    addsd   %xmm13, %xmm13
    addsd   %xmm13, %xmm13         # 4 qD
    subsd   %xmm13, %xmm12         # 3qC - 4qD
    addsd   %xmm4, %xmm12          # s4
    mulsd   %xmm11, %xmm11
    mulsd   %xmm12, %xmm12
    mulsd   16(%rsp), %xmm11
    mulsd   64(%rsp), %xmm12
    addsd   %xmm12, %xmm11         # beta3

    # ---- tau5 = |beta1 - beta3| ----
    movapd  %xmm5, %xmm13
    subsd   %xmm11, %xmm13
    xorpd   %xmm14, %xmm14
    movapd  %xmm14, %xmm15
    subsd   %xmm13, %xmm15         # -(beta1-beta3)
    maxsd   %xmm15, %xmm13         # tau5

    # ---- t_k = 1 + tau5/(beta_k + eps) ----
    addsd   72(%rsp), %xmm5
    addsd   72(%rsp), %xmm10
    addsd   72(%rsp), %xmm11
    movapd  %xmm13, %xmm14
    divsd   %xmm5, %xmm14
    addsd   104(%rsp), %xmm14      # t1
    movapd  %xmm13, %xmm15
    divsd   %xmm10, %xmm15
    addsd   104(%rsp), %xmm15      # t2
    movapd  %xmm13, %xmm12
    divsd   %xmm11, %xmm12
    addsd   104(%rsp), %xmm12      # t3

    # ---- right-face weights (gamma+ = 0.1, 0.6, 0.3) ----
    movapd  %xmm14, %xmm5
    mulsd   80(%rsp), %xmm5        # a1 = 0.1 t1
    movapd  %xmm15, %xmm6
    mulsd   88(%rsp), %xmm6        # a2 = 0.6 t2
    movapd  %xmm12, %xmm7
    mulsd   96(%rsp), %xmm7        # a3 = 0.3 t3
    movapd  %xmm5, %xmm9
    addsd   %xmm6, %xmm9
    addsd   %xmm7, %xmm9           # sum_p
    divsd   %xmm9, %xmm5           # w1
    divsd   %xmm9, %xmm6           # w2
    divsd   %xmm9, %xmm7           # w3

    # ---- P1 = (1/3)qA - (7/6)qB + (11/6)qC -> xmm10 ----
    movapd  %xmm0, %xmm10
    mulsd   24(%rsp), %xmm10
    movapd  %xmm1, %xmm11
    mulsd   48(%rsp), %xmm11
    subsd   %xmm11, %xmm10
    movapd  %xmm2, %xmm11
    mulsd   56(%rsp), %xmm11
    addsd   %xmm11, %xmm10         # P1
    # ---- P2 = -(1/6)qB + (5/6)qC + (1/3)qD -> xmm13 ----
    movapd  %xmm1, %xmm11
    mulsd   32(%rsp), %xmm11
    pxor    %xmm13, %xmm13
    subsd   %xmm11, %xmm13         # -(1/6) qB
    movapd  %xmm2, %xmm11
    mulsd   40(%rsp), %xmm11
    addsd   %xmm11, %xmm13
    movapd  %xmm3, %xmm11
    mulsd   24(%rsp), %xmm11
    addsd   %xmm11, %xmm13         # P2
    # ---- P3 = (1/3)qC + (5/6)qD - (1/6)qE -> xmm11 ----
    movapd  %xmm2, %xmm11
    mulsd   24(%rsp), %xmm11
    movapd  %xmm3, %xmm9
    mulsd   40(%rsp), %xmm9
    addsd   %xmm9, %xmm11
    movapd  %xmm4, %xmm9
    mulsd   32(%rsp), %xmm9
    subsd   %xmm9, %xmm11          # P3

    # u+ = f (w1 P1 + w2 P2 + w3 P3) + (1-f) qC
    mulsd   %xmm10, %xmm5
    mulsd   %xmm13, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm11, %xmm7
    addsd   %xmm7, %xmm5
    mulsd   %xmm8, %xmm5
    movsd   104(%rsp), %xmm9
    subsd   %xmm8, %xmm9           # 1 - f
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm5           # u+ -> xmm5

    # ---- left-face weights (gamma- = 0.3, 0.6, 0.1) ----
    movapd  %xmm14, %xmm6
    mulsd   96(%rsp), %xmm6        # 0.3 t1
    movapd  %xmm15, %xmm7
    mulsd   88(%rsp), %xmm7        # 0.6 t2
    movapd  %xmm12, %xmm9
    mulsd   80(%rsp), %xmm9        # 0.1 t3
    movapd  %xmm6, %xmm10
    addsd   %xmm7, %xmm10
    addsd   %xmm9, %xmm10          # sum_m
    divsd   %xmm10, %xmm6          # w1m
    divsd   %xmm10, %xmm7          # w2m
    divsd   %xmm10, %xmm9          # w3m

    # ---- M1 = -(1/6)qA + (5/6)qB + (1/3)qC -> xmm13 ----
    movapd  %xmm0, %xmm11
    mulsd   32(%rsp), %xmm11
    pxor    %xmm13, %xmm13
    subsd   %xmm11, %xmm13         # -(1/6) qA
    movapd  %xmm1, %xmm11
    mulsd   40(%rsp), %xmm11
    addsd   %xmm11, %xmm13
    movapd  %xmm2, %xmm11
    mulsd   24(%rsp), %xmm11
    addsd   %xmm11, %xmm13         # M1
    # ---- M2 = (1/3)qB + (5/6)qC - (1/6)qD -> xmm11 ----
    movapd  %xmm1, %xmm11
    mulsd   24(%rsp), %xmm11
    movapd  %xmm2, %xmm14
    mulsd   40(%rsp), %xmm14
    addsd   %xmm14, %xmm11
    movapd  %xmm3, %xmm14
    mulsd   32(%rsp), %xmm14
    subsd   %xmm14, %xmm11         # M2
    # ---- M3 = (11/6)qC - (7/6)qD + (1/3)qE -> xmm14 ----
    movapd  %xmm2, %xmm14
    mulsd   56(%rsp), %xmm14
    movapd  %xmm3, %xmm15
    mulsd   48(%rsp), %xmm15
    subsd   %xmm15, %xmm14
    movapd  %xmm4, %xmm15
    mulsd   24(%rsp), %xmm15
    addsd   %xmm15, %xmm14         # M3

    # u- = f (w1m M1 + w2m M2 + w3m M3) + (1-f) qC
    mulsd   %xmm13, %xmm6
    mulsd   %xmm11, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm14, %xmm9
    addsd   %xmm9, %xmm6
    mulsd   %xmm8, %xmm6
    movsd   104(%rsp), %xmm10
    subsd   %xmm8, %xmm10          # 1 - f
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm6          # u- -> xmm6

    # ---- monotonicity: if (u+ - q)(q - u-) <= 0 then u+ = u- = q ----
    movapd  %xmm5, %xmm7
    subsd   %xmm2, %xmm7           # u+ - qC
    movapd  %xmm2, %xmm9
    subsd   %xmm6, %xmm9           # qC - u-
    mulsd   %xmm9, %xmm7           # product
    pxor    %xmm9, %xmm9
    comisd  %xmm9, %xmm7
    ja      .Lskip
    movapd  %xmm2, %xmm5           # u+ = qC
    movapd  %xmm2, %xmm6           # u- = qC
.Lskip:
    # ---- floor the stored density (v == 0) and pressure (v == 4) ----
    cmp     $7, %r9
    jne     .Lchkp
    movsd   (%rsp), %xmm10         # smalldens
    maxsd   %xmm10, %xmm5
    maxsd   %xmm10, %xmm6
.Lchkp:
    cmp     $3, %r9
    jne     .Lstore
    movsd   8(%rsp), %xmm10        # smallpres
    maxsd   %xmm10, %xmm5
    maxsd   %xmm10, %xmm6
.Lstore:
    movsd   %xmm5, (%rdx)          # qp[7i+v] = u+
    movsd   %xmm6, (%rcx)          # qm[7i+v] = u-

    add     $8, %rax
    add     $8, %rdx
    add     $8, %rcx
    dec     %r9
    jnz     .Lvarloop

    dec     %r8
    jnz     .Lcellloop

    add     $136, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   spark_weno, .-spark_weno

    .section .rodata
.Lc_one:  .double 1.0
.Lc_half: .double 0.5
.Lc_025:  .double 0.25
.Lc_eps:  .double 1.0e-36
.Lc_g1p:  .double 0.1
.Lc_g2p:  .double 0.6
.Lc_g3p:  .double 0.3
