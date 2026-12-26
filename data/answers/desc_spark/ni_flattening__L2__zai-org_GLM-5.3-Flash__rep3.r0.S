# ni_flattening - flattening coefficients for a 7-variable primitive state array
#
# void ni_flattening(long n, const double *q, double *flat)
#
# q: 7 doubles per cell, cells -2 .. n+1 ; cell i starts at q[7*(i+2)]:
#    [0]=density, [1]=u(x-velocity), [2]=v, [3]=w, [4]=p, [5]=gamma, [6]=e
# flat[i] = f_i for 0 <= i < n
#
# Byte offsets from q (r = 56*i is the base for cell i):
#   p_{i-2}: r+32   u_i    : r+120  p_i : r+144  gamma_i: r+152
#   p_{i-1}: r+88   u_{i+1}: r+176
#   p_{i+1}: r+200
#   p_{i+2}: r+256

    .text
    .p2align 4
    .globl ni_flattening
    .type  ni_flattening, @function
ni_flattening:
    test   %rdi, %rdi             # n <= 0 -> nothing to do
    jle    .Ldone

    # ---- constants kept in registers across the loop ---------------------
    movsd  .Lc_one(%rip), %xmm8   # 1.0
    movsd  .Lc_085(%rip), %xmm9   # 0.85
    movsd  .Lc_075(%rip), %xmm10  # 0.75
    movsd  .Lc_eta(%rip), %xmm13  # eta = 1e-99
    xorpd  %xmm14, %xmm14         # 0.0
    movapd %xmm9,  %xmm11
    subsd  %xmm10, %xmm11         # 0.85 - 0.75  (a-slope)
    movsd  .Lc_025(%rip), %xmm0
    movapd %xmm10, %xmm12
    subsd  %xmm0,  %xmm12         # 0.75 - 0.25  (Z-slope)

    mov    %rdx, %rcx             # flat pointer
    xor    %r8d, %r8d             # r8 = 56*i  (byte offset of cell i-2 in q)
    mov    %rdi, %r10             # loop countdown

    .p2align 4
.Lloop:
    movsd  88(%rsi,%r8),  %xmm0   # p_{i-1}
    movsd  200(%rsi,%r8), %xmm1   # p_{i+1}
    movsd  256(%rsi,%r8), %xmm2   # p_{i+2}
    movsd  32(%rsi,%r8),  %xmm3   # p_{i-2}
    movsd  144(%rsi,%r8), %xmm4   # p_i
    movsd  152(%rsi,%r8), %xmm5   # gamma_i
    movsd  120(%rsi,%r8), %xmm6   # u_i
    movsd  176(%rsi,%r8), %xmm7   # u_{i+1}

    # dp = |p_{i+1} - p_{i-1}|
    movapd %xmm1, %xmm15          # tmp = p_{i+1}
    subsd  %xmm0, %xmm1           # p_{i+1} - p_{i-1}
    subsd  %xmm15,%xmm0           # exact negative of that difference
    maxsd  %xmm0, %xmm1           # dp = |...|
    movapd %xmm1, %xmm15          # save dp

    # den2 = |p_{i+2} - p_{i-2}| ; m = max(eta, den2)
    movapd %xmm2, %xmm0           # tmp = p_{i+2}
    subsd  %xmm3, %xmm2           # p_{i+2} - p_{i-2}
    subsd  %xmm0, %xmm3           # exact negative
    maxsd  %xmm3, %xmm2           # |...|
    maxsd  %xmm13,%xmm2           # m = max(eta, den2)
    divsd  %xmm2, %xmm1           # b = dp / m

    # a = max(0, min(1, (0.85 - b)/(0.85 - 0.75)))
    movapd %xmm9, %xmm0           # 0.85
    subsd  %xmm1, %xmm0           # 0.85 - b
    divsd  %xmm11,%xmm0           # / (0.85 - 0.75)
    minsd  %xmm8, %xmm0           # min(1, ...)
    maxsd  %xmm14,%xmm0           # max(0, ...)  -> a

    # Z = dp / (gamma_i * p_i)
    mulsd  %xmm4, %xmm5           # gamma * p
    divsd  %xmm5, %xmm15          # Z

    # s = min(1, (0.75 - Z)/(0.75 - 0.25))
    movapd %xmm10,%xmm2           # 0.75
    subsd  %xmm15,%xmm2           # 0.75 - Z
    divsd  %xmm12,%xmm2           # / (0.75 - 0.25)
    minsd  %xmm8, %xmm2           # s = min(1, ...)

    # f_i = 1 unless u_{i+1} < u_i
    ucomisd %xmm6, %xmm7          # compare u_{i+1} with u_i
    jae    .Lisone                # u_{i+1} >= u_i  -> f = 1
    maxsd  %xmm0, %xmm2           # f = max(a, s)
    movsd  %xmm2, (%rcx)
    jmp    .Ladv
.Lisone:
    movsd  %xmm8, (%rcx)          # f = 1
.Ladv:
    addq   $56, %r8               # next cell
    addq   $8,  %rcx              # next flat entry
    decq   %r10
    jnz    .Lloop
.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
.Lc_eta: .double 1e-99
.Lc_one: .double 1.0
.Lc_085: .double 0.85
.Lc_075: .double 0.75
.Lc_025: .double 0.25
