    .text
    .globl ni_flattening
    .type ni_flattening, @function

# void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
#
# q layout: cell i at q + 7*(i+2) doubles = 56*(i+2) bytes
#   v: 0=rho, 1=u(x-vel), 2=v, 3=w, 4=p, 5=gamma, 6=eint
#
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovsd  .LC_eta(%rip),   %xmm8     # eta = 1e-99
    vmovsd  .LC_085(%rip),   %xmm9     # 0.85
    vmovsd  .LC_ten(%rip),   %xmm10    # 1/(0.85-0.75) = 10.0
    vmovsd  .LC_075(%rip),   %xmm11    # 0.75
    vmovsd  .LC_two(%rip),   %xmm12    # 1/(0.75-0.25) = 2.0
    vmovsd  .LC_one(%rip),   %xmm13    # 1.0
    vxorpd  %xmm14, %xmm14, %xmm14     # 0.0
    vmovsd  .LC_absmask(%rip), %xmm15  # 0x7fffffffffffffff

    addq    $112, %rsi                 # rsi -> cell 0
    xorq    %rcx, %rcx                 # i = 0

.Lloop:
    # byte offsets from rsi: i-2:-112  i-1:-56  i:0  i+1:+56  i+2:+112
    # pressure is +32, gamma +40, x-velocity +8

    # dp = |p_{i+1} - p_{i-1}|
    vmovsd   88(%rsi), %xmm0           # p_{i+1}
    vsubsd  -24(%rsi), %xmm0, %xmm0    # - p_{i-1}
    vandpd  %xmm15, %xmm0, %xmm0       # dp

    # denom = max(eta, |p_{i+2} - p_{i-2}|)
    vmovsd   144(%rsi), %xmm1          # p_{i+2}
    vsubsd   -80(%rsi), %xmm1, %xmm1   # - p_{i-2}
    vandpd  %xmm15, %xmm1, %xmm1
    vmaxsd  %xmm8, %xmm1, %xmm1

    # b = dp / denom
    vdivsd  %xmm1, %xmm0, %xmm2

    # Z = dp / (gamma_i * p_i)
    vmovsd  40(%rsi), %xmm3            # gamma_i
    vmulsd  32(%rsi), %xmm3, %xmm3     # gamma_i * p_i
    vdivsd  %xmm3, %xmm0, %xmm3        # Z

    # a = max(0, min(1, (0.85 - b) * 10))
    vsubsd  %xmm2, %xmm9, %xmm4
    vmulsd  %xmm10, %xmm4, %xmm4
    vminsd  %xmm13, %xmm4, %xmm4
    vmaxsd  %xmm14, %xmm4, %xmm4       # a

    # t = min(1, (0.75 - Z) * 2) ; f = max(a, t)
    vsubsd  %xmm3, %xmm11, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vminsd  %xmm13, %xmm5, %xmm5
    vmaxsd  %xmm4, %xmm5, %xmm5        # f

    # flat_i = (u_{i+1} < u_i) ? f : 1.0
    vmovsd  64(%rsi), %xmm6            # u_{i+1}
    vmovsd   8(%rsi), %xmm7            # u_i
    vcmpltsd %xmm7, %xmm6, %xmm6       # mask
    vblendvpd %xmm6, %xmm5, %xmm13, %xmm5

    vmovsd  %xmm5, (%rdx)

    addq    $56, %rsi
    addq    $8, %rdx
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
.LC_eta:
    .double 1e-99
.LC_085:
    .double 0.85
.LC_ten:
    .double 10.0
.LC_075:
    .double 0.75
.LC_two:
    .double 2.0
.LC_one:
    .double 1.0
.LC_absmask:
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
