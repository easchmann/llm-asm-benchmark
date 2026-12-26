    .text
    .globl ni_flattening
    .type ni_flattening, @function

# void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    # cell-0 base pointer: q + 7*2*8 = q + 112
    leaq    112(%rsi), %rax         # rax = &Q(i,0), starts at i=0

    vmovsd  .LC_085(%rip),  %xmm8   # 0.85
    vmovsd  .LC_inv010(%rip), %xmm9 # 1/0.10 == 10.0
    vmovsd  .LC_075(%rip),  %xmm10  # 0.75
    vmovsd  .LC_inv050(%rip), %xmm11# 1/0.50 == 2.0
    vmovsd  .LC_one(%rip),  %xmm12  # 1.0
    vmovsd  .LC_tiny(%rip), %xmm13  # 1e-99
    vxorpd  %xmm14, %xmm14, %xmm14  # 0.0
    vmovsd  .LC_absmask(%rip), %xmm15 # 0x7fffffffffffffff

    xorl    %ecx, %ecx              # i = 0

    .p2align 4
.Lloop:
    # ---- dp = |Q(i+1,PRES) - Q(i-1,PRES)| ----
    vmovsd  32+56(%rax), %xmm0      # Q(i+1,PRES)
    vsubsd  32-56(%rax), %xmm0, %xmm0
    vandpd  %xmm15, %xmm0, %xmm0    # dp

    # ---- dp2 = |Q(i+2,PRES) - Q(i-2,PRES)| ----
    vmovsd  32+112(%rax), %xmm1     # Q(i+2,PRES)
    vsubsd  32-112(%rax), %xmm1, %xmm1
    vandpd  %xmm15, %xmm1, %xmm1    # dp2

    # ---- den = max(dp2, 1e-99)  [C: dp2 > 1e-99 ? dp2 : 1e-99] ----
    vmaxsd  %xmm13, %xmm1, %xmm1

    # ---- b = dp / den ----
    vdivsd  %xmm1, %xmm0, %xmm2     # b

    # ---- z = dp / (Q(i,GAMC) * Q(i,PRES)) ----
    vmovsd  40(%rax), %xmm3         # gamc
    vmulsd  32(%rax), %xmm3, %xmm3  # gamc*pres
    vdivsd  %xmm3, %xmm0, %xmm3     # z

    # ---- a = clamp((0.85 - b)/0.10, 0, 1) ----
    vsubsd  %xmm2, %xmm8, %xmm4     # 0.85 - b
    vmulsd  %xmm9, %xmm4, %xmm4     # * 10
    vminsd  %xmm12, %xmm4, %xmm4    # a = a < 1 ? a : 1
    vmaxsd  %xmm14, %xmm4, %xmm4    # a = a > 0 ? a : 0

    # ---- f = 1.0 ; if (Q(i+1,VELX) < Q(i,VELX)) { ... } ----
    vmovsd  %xmm12, %xmm12, %xmm5   # f = 1.0
    vmovsd  8+56(%rax), %xmm6       # Q(i+1,VELX)
    vcomisd 8(%rax), %xmm6          # compare with Q(i,VELX)
    jae     .Lstore                 # not (v_{i+1} < v_i)  -> f stays 1.0

    # fz = min((0.75 - z)/0.50, 1.0)
    vsubsd  %xmm3, %xmm10, %xmm7    # 0.75 - z
    vmulsd  %xmm11, %xmm7, %xmm7    # * 2
    vminsd  %xmm12, %xmm7, %xmm7    # fz = fz < 1 ? fz : 1
    # f = a > fz ? a : fz
    vmaxsd  %xmm7, %xmm4, %xmm5

.Lstore:
    # flat[i] = f < 1.0 ? f : 1.0
    vminsd  %xmm12, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%rcx,8)

    addq    $56, %rax               # advance one cell (7 doubles)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
.LC_085:
    .double 0.85
.LC_inv010:
    .double 10.0
.LC_075:
    .double 0.75
.LC_inv050:
    .double 2.0
.LC_one:
    .double 1.0
.LC_tiny:
    .double 1e-99
.LC_absmask:
    .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
