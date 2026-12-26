# ni_flattening: compute flattening coefficients for a 1D array of cells
# void ni_flattening(long n, const double *q, double *flat)
#
# q layout: for cell i (-2 <= i <= n+1), 7 doubles starting at
#           q[7*(i+2) + v], v in {0:rho,1:u,2:v,3:w,4:p,5:gamma,6:e}
#
# Calling convention: rdi = n, rsi = q, rdx = flat  (SysV AMD64)

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .align 8
const_eta:
    .double 1e-99
const_085:
    .double 0.85
const_01:
    .double 0.1
const_075:
    .double 0.75
const_05:
    .double 0.5
const_zero:
    .double 0.0
const_one:
    .double 1.0

    .section .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    # r8 = &q[7*(0+2)] = base pointer for "cell 0" record (density field)
    leaq    112(%rsi), %r8
    movq    %rdx, %r9           # r9 = flat pointer, advances by 8 bytes per cell
    movq    %rdi, %r10          # r10 = remaining cell count

.Lloop:
    # dp = |p_{i+1} - p_{i-1}|
    movsd   88(%r8), %xmm0          # p_ip1
    subsd   -24(%r8), %xmm0         # xmm0 = p_ip1 - p_im1
    andpd   abs_mask(%rip), %xmm0   # xmm0 = dp

    # denom = max(eta, |p_{i+2} - p_{i-2}|)
    movsd   144(%r8), %xmm1         # p_ip2
    subsd   -80(%r8), %xmm1         # xmm1 = p_ip2 - p_im2
    andpd   abs_mask(%rip), %xmm1   # xmm1 = |p_ip2 - p_im2|
    movsd   const_eta(%rip), %xmm2
    maxsd   %xmm1, %xmm2            # xmm2 = max(eta, |...|)

    # b = dp / denom
    movsd   %xmm0, %xmm3
    divsd   %xmm2, %xmm3            # xmm3 = b

    # a = clamp01((0.85 - b) / 0.1)
    movsd   const_085(%rip), %xmm4
    subsd   %xmm3, %xmm4            # 0.85 - b
    divsd   const_01(%rip), %xmm4
    maxsd   const_zero(%rip), %xmm4
    minsd   const_one(%rip), %xmm4  # xmm4 = a

    # Z = dp / (gamma_i * p_i)
    movsd   32(%r8), %xmm5          # p_i
    mulsd   40(%r8), %xmm5          # gamma_i * p_i
    movsd   %xmm0, %xmm6
    divsd   %xmm5, %xmm6            # xmm6 = Z

    # g = clamp01((0.75 - Z) / 0.5)
    movsd   const_075(%rip), %xmm7
    subsd   %xmm6, %xmm7            # 0.75 - Z
    divsd   const_05(%rip), %xmm7
    maxsd   const_zero(%rip), %xmm7
    minsd   const_one(%rip), %xmm7  # xmm7 = g

    # xmm4 = max(a, g)
    maxsd   %xmm7, %xmm4

    # condition: u_{i+1} < u_i  -> f = max(a,g); else f = 1.0
    movsd   8(%r8), %xmm0           # u_i
    movsd   64(%r8), %xmm1          # u_ip1
    ucomisd %xmm0, %xmm1            # compares u_ip1 (dst) to u_i (src); CF=1 if u_ip1 < u_i
    jb      .Luse_f
    movsd   const_one(%rip), %xmm4
.Luse_f:
    movsd   %xmm4, (%r9)

    addq    $56, %r8
    addq    $8, %r9
    decq    %r10
    jnz     .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening
