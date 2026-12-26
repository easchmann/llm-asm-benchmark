# void spark_flattening(long n, const double *q, double *flat)
#
# System V AMD64:  rdi = n,  rsi = q,  rdx = flat
#
# q holds n+6 cells numbered -3 .. n+2, each 7 doubles stored
# consecutively: 0 = rho, 1 = ux, 2 = uy, 3 = uz, 4 = p, 5 = gamma, 6 = uvol,
# so value v of cell i is at q[7*(i+3)+v] == byte offset 56*(i+3) + 8*v.
#
# For j = -1 .. n  (exactly the f values needed by flat[i], 0 <= i < n):
#   dp  = |p_{j+1} - p_{j-1}|
#   dd  = |p_{j+2} - p_{j-2}|
#   b   = dp / max(1e-99, dd)
#   Z   = dp / (gamma_j * p_j)
#   a   = max(0, min(1, (0.85 - b) / (0.85 - 0.75)))
#   t   = min(1, (0.75 - Z) / (0.75 - 0.25))
#   f_j = max(a, t)  if u_{j+1} < u_{j-1}
#       = 1          otherwise
#   flat[i] = min(f_{i-1}, f_i, f_{i+1})
#
# Every floating point operation is performed in exactly the order given
# above, so the results are bit identical to a plain double implementation.
#
# The velocity test uses VCOMISD + SETA (true iff u_{j-1} > u_{j+1} and both
# operands are ordered), which is exactly the C condition u_{j+1} < u_{j-1}.
# The resulting flag is turned into an all-ones/all-zero mask and used to
# select between max(a,t) and 1.0 without any blend instruction.

    .section .rodata
    .align  32
.L_abs:                         # sign-clearing mask (128 bit)
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.L_c085:
    .double 0.85
.L_c075:
    .double 0.75
.L_one:
    .double 1.0
.L_zero:
    .double 0.0
.L_eta:
    .double 1e-99

# ---------------------------------------------------------------------------
# FCELL: compute f_j for the cell whose element 0 is at (%rbx), i.e.
#        %rbx = q + 56*(j + 3).  Result is left in %xmm0.
#
#  cell j-2 : p  at -80(%rbx)
#  cell j-1 : ux at -48(%rbx), p at -24(%rbx)
#  cell j   : p  at +32(%rbx), gamma at +40(%rbx)
#  cell j+1 : ux at +64(%rbx), p at +88(%rbx)
#  cell j+2 : p  at +144(%rbx)
#
#  Scratch: xmm0..xmm7, rax, flags.  (%xmm8..%xmm10 hold the sliding window,
#  %xmm15 = (0.85 - 0.75) rounded to double.)
# ---------------------------------------------------------------------------
    .macro  FCELL
        # ---- dp = |p_{j+1} - p_{j-1}| -------------------------------
        vmovsd  -24(%rbx), %xmm1              # p_{j-1}
        vmovsd   88(%rbx), %xmm2              # p_{j+1}
        vsubsd   %xmm1, %xmm2, %xmm3          # p_{j+1} - p_{j-1}
        vandpd   .L_abs(%rip), %xmm3, %xmm3   # dp

        # ---- dd = |p_{j+2} - p_{j-2}| -------------------------------
        vmovsd  -80(%rbx), %xmm1              # p_{j-2}
        vmovsd  144(%rbx), %xmm2              # p_{j+2}
        vsubsd   %xmm1, %xmm2, %xmm2          # p_{j+2} - p_{j-2}
        vandpd   .L_abs(%rip), %xmm2, %xmm2   # dd

        # ---- b = dp / max(eta, dd) ---------------------------------
        vmovsd  .L_eta(%rip), %xmm4
        vmaxsd   %xmm2, %xmm4, %xmm4          # max(dd, eta)
        vdivsd   %xmm4, %xmm3, %xmm4          # b

        # ---- a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) --------
        vmovsd  .L_c085(%rip), %xmm5
        vsubsd   %xmm4, %xmm5, %xmm5          # 0.85 - b
        vdivsd   %xmm15, %xmm5, %xmm5         # / (0.85 - 0.75)
        vmovsd  .L_one(%rip), %xmm6
        vminsd   %xmm5, %xmm6, %xmm5          # min(1, x)
        vmovsd  .L_zero(%rip), %xmm6
        vmaxsd   %xmm5, %xmm6, %xmm1          # a  in xmm1

        # ---- Z = dp / (gamma_j * p_j) ------------------------------
        vmovsd   32(%rbx), %xmm2              # p_j
        vmovsd   40(%rbx), %xmm6              # gamma_j
        vmulsd   %xmm2, %xmm6, %xmm6          # gamma_j * p_j
        vdivsd   %xmm6, %xmm3, %xmm3          # Z

        # ---- t = min(1, (0.75 - Z) / (0.75 - 0.25)) ----------------
        vmovsd  .L_c075(%rip), %xmm4
        vsubsd   %xmm3, %xmm4, %xmm4          # 0.75 - Z
        vaddsd   %xmm4, %xmm4, %xmm4          # / 0.5  (exact)
        vmovsd  .L_one(%rip), %xmm6
        vminsd   %xmm4, %xmm6, %xmm4          # t  in xmm4

        # ---- g = max(a, t) -----------------------------------------
        vmaxsd   %xmm4, %xmm1, %xmm2          # g = max(a, t)  in xmm2

        # ---- cond = (u_{j+1} < u_{j-1}) ----------------------------
        vmovsd  -48(%rbx), %xmm5              # u_{j-1}
        vmovsd   64(%rbx), %xmm6              # u_{j+1}
        xorl    %eax, %eax
        vcomisd  %xmm6, %xmm5                 # compare u_{j-1} ? u_{j+1}
        seta    %al                           # 1 iff u_{j-1} > u_{j+1} (ordered)
        negq    %rax                          # all ones iff condition holds
        movq    %rax, %xmm7                   # mask (low qword)

        # ---- f = cond ? g : 1.0 ------------------------------------
        vandpd   %xmm7, %xmm2, %xmm2          # cond ? g : 0
        vmovsd  .L_one(%rip), %xmm0           # 1.0
        vandnpd  %xmm0, %xmm7, %xmm0          # ~mask & 1.0 : cond ? 0 : 1
        vaddpd   %xmm2, %xmm0, %xmm0          # f_j  in xmm0
    .endm

# ---------------------------------------------------------------------------
    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
    .align  16
spark_flattening:
    push    %rbx

    test    %rdi, %rdi
    jle     .Ldone                            # n <= 0: nothing to do

    # %xmm15 = (0.85 - 0.75) as a double (0.85 and 0.75 are not exact)
    vmovsd  .L_c085(%rip), %xmm15
    vsubsd  .L_c075(%rip), %xmm15, %xmm15

    # %rbx = q + 56*(j+3); start with j = -1
    leaq    112(%rsi), %rbx

    FCELL                                     # f_{-1}
    vmovapd %xmm0, %xmm8
    addq    $56, %rbx
    FCELL                                     # f_0
    vmovapd %xmm0, %xmm9
    addq    $56, %rbx
    FCELL                                     # f_1
    vmovapd %xmm0, %xmm10

.Lloop:
    # flat[i] = min(f_{i-1}, f_i, f_{i+1})
    vmovapd %xmm8, %xmm0
    vminsd  %xmm9, %xmm0, %xmm0
    vminsd  %xmm10, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx

    subq    $1, %rdi
    jz      .Ldone

    # advance to cell i+2 and slide the (f_{i-1}, f_i, f_{i+1}) window
    addq    $56, %rbx
    FCELL
    vmovapd %xmm9, %xmm8
    vmovapd %xmm10, %xmm9
    vmovapd %xmm0, %xmm10
    jmp     .Lloop

.Ldone:
    pop     %rbx
    ret

    .size   spark_flattening, .-spark_flattening

    .section .note.GNU-stack,"",@progbits
