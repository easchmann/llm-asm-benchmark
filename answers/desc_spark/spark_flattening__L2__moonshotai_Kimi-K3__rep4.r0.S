# void spark_flattening(long n, const double *q, double *flat)
# System V AMD64: rdi = n, rsi = q, rdx = flat
#
# Layout: cell c (cells -3 .. n+2), field v at q[7*(c+3)+v], i.e.
# byte offset 56*(c+3)+8*v.  For a given j, with base O = 56*j:
#   p[j-2] @ O+88   p[j-1] @ O+144  p[j] @ O+200  p[j+1] @ O+256  p[j+2] @ O+312
#   gamma[j] @ O+208   u[j-1] @ O+120   u[j+1] @ O+232
#
# flat[i] = min(f[i-1], f[i], f[i+1]); f[j] is computed once and the
# last two values are carried in xmm10/xmm11.

        .section .rodata
        .p2align 4
abs_mask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
eta_c:  .double 1e-99
c085:   .double 0.85
c075:   .double 0.75
one_c:  .double 1.0
half_c: .double 0.5

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

# Compute f_j for the j selected by r8 (= 56*j bytes). Result in xmm3.
# Clobbers xmm0-xmm7. Uses constants xmm12=0, xmm13=1, xmm14=0.85-0.75,
# xmm15=abs mask.
.macro F_AT_R8
        movsd   256(%rsi,%r8), %xmm0      # p[j+1]
        subsd   144(%rsi,%r8), %xmm0      # p[j+1] - p[j-1]
        andpd   %xmm15, %xmm0             # Dp = |p[j+1]-p[j-1]|
        movaps  %xmm0, %xmm2              # keep Dp

        movsd   312(%rsi,%r8), %xmm1      # p[j+2]
        subsd   88(%rsi,%r8), %xmm1       # p[j+2] - p[j-2]
        andpd   %xmm15, %xmm1             # |p[j+2]-p[j-2]|
        maxsd   eta_c(%rip), %xmm1        # max(eta, ...)
        divsd   %xmm1, %xmm0              # b = Dp / max(eta, ...)

        movsd   c085(%rip), %xmm3
        subsd   %xmm0, %xmm3              # 0.85 - b
        divsd   %xmm14, %xmm3             # / (0.85 - 0.75)
        maxsd   %xmm12, %xmm3             # max(0, ...)
        minsd   %xmm13, %xmm3             # a = min(1, ...)

        movsd   208(%rsi,%r8), %xmm5      # gamma[j]
        mulsd   200(%rsi,%r8), %xmm5      # gamma[j]*p[j]
        divsd   %xmm5, %xmm2              # Z = Dp/(gamma*p)

        movsd   c075(%rip), %xmm6
        subsd   %xmm2, %xmm6              # 0.75 - Z
        divsd   half_c(%rip), %xmm6       # / (0.75 - 0.25)
        minsd   %xmm13, %xmm6             # g = min(1, ...)

        movsd   232(%rsi,%r8), %xmm7      # u[j+1]
        cmpltsd 120(%rsi,%r8), %xmm7      # mask = (u[j+1] < u[j-1])
        maxsd   %xmm6, %xmm3              # max(a, g)
        andpd   %xmm7, %xmm3              # keep if compressive
        andnpd  %xmm13, %xmm7             # (~mask) & 1.0
        orpd    %xmm7, %xmm3              # f_j = compressive ? max(a,g) : 1
.endm

spark_flattening:
        movaps  abs_mask(%rip), %xmm15    # |x| mask
        movsd   one_c(%rip), %xmm13       # 1.0
        xorps   %xmm12, %xmm12            # 0.0
        movsd   c085(%rip), %xmm14
        subsd   c075(%rip), %xmm14        # 0.85 - 0.75 (exact in double)

        movq    $-56, %r8                 # j = -1
        F_AT_R8
        movaps  %xmm3, %xmm10             # f[-1]
        xorl    %r8d, %r8d                # j = 0
        F_AT_R8
        movaps  %xmm3, %xmm11             # f[0]
        movq    $56, %r8                  # j = i+1 for i = 0

.Lloop:
        F_AT_R8                           # xmm3 = f[i+1]
        movaps  %xmm10, %xmm4
        minsd   %xmm11, %xmm4
        minsd   %xmm3, %xmm4              # min(f[i-1], f[i], f[i+1])
        movsd   %xmm4, (%rdx)             # flat[i]
        addq    $8, %rdx
        movaps  %xmm11, %xmm10            # shift window
        movaps  %xmm3, %xmm11
        addq    $56, %r8                  # next cell
        decq    %rdi
        jnz     .Lloop
        ret
        .size   spark_flattening, .-spark_flattening

        .section .note.GNU-stack,"",@progbits
