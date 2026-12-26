.text
.globl spark_flattening
.type spark_flattening,@function

# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
#
# q layout: cell index i in [-3, n+2], 7 doubles per cell at q[7*(i+3)+v]
# v: 0=density,1=xvel,2=yvel,3=zvel,4=pressure,5=gamma,6=intenergy
#
# We compute f_j for j in [-1, n] inclusive range as needed, but since
# flat[i] needs f_{i-1},f_i,f_{i+1}, and each f_j needs j-2..j+2,
# the whole computation only touches cells i-3..i+3, within guard range.
#
# Helper logic for f_j (j given in r8, as cell index, signed):
#   base = 7*(j+3)
#   p(k) = q[7*(j+3+k)*8 + 4*8]  (k in -2..2)
#   u(k) = q[7*(j+3+k)*8 + 1*8]
#   gamma_j = q[base*8 + 5*8]
#   p_j = q[base*8 + 4*8]
#   dp = |p(1) - p(-1)|
#   denom = |p(2) - p(-2)|, denom = max(denom, eta)
#   b = dp / denom
#   Z = dp / (gamma_j * p_j)
#   a = clamp((0.85-b)/0.10, 0, 1)
#   if u(1) < u(-1):
#       t = clamp((0.75-Z)/0.50, 0, 1)
#       f = max(a, t)
#   else:
#       f = 1.0
#
# We'll implement this as a small inline macro-like code block, called
# via a local label with parameters passed in registers, using call/ret
# within the same translation unit is disallowed? The requirement says
# "Do not call any other function." We'll avoid any CALL instruction
# entirely, and just inline the computation using a loop-less expansion
# by writing it as a subroutine reached via jmp/ret is also a call-like
# mechanism; to be safe, we fully inline via a macro using .macro.

.macro COMPUTE_F dst, jreg
    # jreg: 64-bit register holding cell index j (signed)
    # dst: xmm register to receive f_j (scalar double, low 64 bits)
    # Uses rax, rcx scratch, xmm8..xmm15 scratch (caller must not need them)
    movq    \jreg, %rax
    addq    $3, %rax          # rax = j+3
    imulq   $7, %rax, %rax    # rax = base index (in units of doubles)
    # pointer to base cell's doubles: rsi + rax*8
    leaq    (%rsi,%rax,8), %rcx   # rcx = &q[base]

    # p_j at offset 4*8 = 32
    movsd   32(%rcx), %xmm0        # xmm0 = p_j

    # p(+1): offset of cell j+1 = base + 7, so +56 bytes, pressure at +4*8
    movsd   56+32(%rcx), %xmm1     # p(1)
    # p(-1): base - 7 cells -> -56 bytes, pressure at +32
    movsd   -56+32(%rcx), %xmm2    # p(-1)

    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3
    andpd   PD_ABS_MASK(%rip), %xmm3   # dp = |p(1)-p(-1)|

    # p(+2): base + 14 cells -> +112 bytes
    movsd   112+32(%rcx), %xmm4
    # p(-2): base - 14 cells -> -112 bytes
    movsd   -112+32(%rcx), %xmm5

    movsd   %xmm4, %xmm6
    subsd   %xmm5, %xmm6
    andpd   PD_ABS_MASK(%rip), %xmm6   # denom_raw = |p(2)-p(-2)|

    movsd   ETA(%rip), %xmm7
    maxsd   %xmm7, %xmm6               # denom = max(denom_raw, eta)

    movsd   %xmm3, %xmm8
    divsd   %xmm6, %xmm8                # b = dp/denom

    # gamma_j at offset 5*8 = 40
    movsd   40(%rcx), %xmm9             # gamma_j
    mulsd   %xmm0, %xmm9                # gamma_j * p_j
    movsd   %xmm3, %xmm10
    divsd   %xmm9, %xmm10                # Z = dp/(gamma_j*p_j)

    # a = clamp((0.85-b)/0.10, 0, 1)
    movsd   C085(%rip), %xmm11
    subsd   %xmm8, %xmm11
    mulsd   C_INV010(%rip), %xmm11
    xorpd   %xmm12, %xmm12
    maxsd   %xmm12, %xmm11
    movsd   C1(%rip), %xmm12
    minsd   %xmm12, %xmm11              # xmm11 = a

    # u(+1): offset of cell j+1 -> base+7 cells -> +56 bytes, xvel at +1*8=8
    movsd   56+8(%rcx), %xmm13
    # u(-1): base-7 cells -> -56 bytes, xvel at +8
    movsd   -56+8(%rcx), %xmm14

    comisd  %xmm14, %xmm13
    jb      1f
    # else branch: f = 1.0
    movsd   C1(%rip), \dst
    jmp     2f
1:
    # t = clamp((0.75-Z)/0.50, 0, 1)
    movsd   C075(%rip), %xmm15
    subsd   %xmm10, %xmm15
    mulsd   C_INV050(%rip), %xmm15
    xorpd   %xmm0, %xmm0
    maxsd   %xmm0, %xmm15
    movsd   C1(%rip), %xmm0
    minsd   %xmm0, %xmm15
    # f = max(a, t)
    movsd   %xmm11, \dst
    maxsd   %xmm15, \dst
2:
.endm

.section .rodata
.align 16
PD_ABS_MASK:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 8
ETA:
    .double 1e-99
C085:
    .double 0.85
C075:
    .double 0.75
C1:
    .double 1.0
C_INV010:
    .double 10.0        # 1/(0.85-0.75) = 10.0
C_INV050:
    .double 2.0         # 1/(0.75-0.25) = 2.0

.text
spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r9, %r9          # r9 = i, loop counter

.Lloop:
    # compute f_{i-1} -> xmm1
    movq    %r9, %r10
    decq    %r10
    COMPUTE_F %xmm1, %r10

    # compute f_i -> xmm2
    movq    %r9, %r10
    COMPUTE_F %xmm2, %r10

    # compute f_{i+1} -> xmm3
    movq    %r9, %r10
    incq    %r10
    COMPUTE_F %xmm3, %r10

    # flat[i] = min(xmm1, xmm2, xmm3)
    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1

    movsd   %xmm1, (%rdx,%r9,8)

    incq    %r9
    cmpq    %rdi, %r9
    jl      .Lloop

.Ldone:
    ret

.size spark_flattening, .-spark_flattening
