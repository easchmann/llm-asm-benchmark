# ni_flattening - compute flattening coefficients
# void ni_flattening(long n, const double *q, double *flat)
# System V AMD64 ABI: n -> rdi, q -> rsi, flat -> rdx

.section .rodata
.align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.align 8
c_eps:  .double 1e-99
c_085:  .double 0.85
c_10:   .double 10.0
c_075:  .double 0.75
c_2:    .double 2.0
c_1:    .double 1.0

.text
.globl ni_flattening
.type ni_flattening,@function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx         # i = 0
    movq    %rsi, %r8          # r8 = q + 56*i  (byte base for cell i's block offset)

.Lloop:
    # d = |p(i+1) - p(i-1)|
    movsd   200(%r8), %xmm0
    subsd   88(%r8), %xmm0
    andpd   abs_mask(%rip), %xmm0      # xmm0 = d

    # denom = max(|p(i+2) - p(i-2)|, 1e-99)
    movsd   256(%r8), %xmm1
    subsd   32(%r8), %xmm1
    andpd   abs_mask(%rip), %xmm1
    movsd   c_eps(%rip), %xmm2
    maxsd   %xmm2, %xmm1               # xmm1 = denom

    # b = d / denom
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2                # xmm2 = b

    # t1 = clamp((0.85 - b) * 10.0, 0, 1)
    movsd   c_085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    mulsd   c_10(%rip), %xmm3
    xorpd   %xmm7, %xmm7
    maxsd   %xmm7, %xmm3
    movsd   c_1(%rip), %xmm7
    minsd   %xmm7, %xmm3                # xmm3 = t1

    # z = d / (gamma(i) * p(i))
    movsd   152(%r8), %xmm4
    mulsd   144(%r8), %xmm4             # gamma*p0
    movapd  %xmm0, %xmm5
    divsd   %xmm4, %xmm5                 # xmm5 = z

    # t2 = min((0.75 - z) * 2.0, 1.0)
    movsd   c_075(%rip), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   c_2(%rip), %xmm6
    minsd   %xmm7, %xmm6                   # xmm6 = t2

    # result = min(max(t1, t2), 1.0)
    maxsd   %xmm6, %xmm3
    minsd   %xmm7, %xmm3                     # xmm3 = candidate result

    # condition: vx(i+1) < vx(i)
    movsd   176(%r8), %xmm4             # vx(i+1)
    movsd   120(%r8), %xmm5             # vx(i)
    comisd  %xmm5, %xmm4
    jb      .Luse_flat
    movsd   c_1(%rip), %xmm3            # otherwise flat[i] = 1.0
.Luse_flat:
    movsd   %xmm3, (%rdx)

    addq    $56, %r8
    addq    $8, %rdx
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

.size ni_flattening, .-ni_flattening
