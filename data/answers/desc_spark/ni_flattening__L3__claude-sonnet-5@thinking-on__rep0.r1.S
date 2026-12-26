# ni_flattening: compute flattening coefficients for n cells
# void ni_flattening(long n, const double *q, double *flat)
# System V AMD64 ABI: rdi=n, rsi=q, rdx=flat

    .section .rodata
    .align 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
c_min:
    .double 1e-99
c_c1:
    .double 0.85
c_c2:
    .double 0.10
c_c3:
    .double 0.75
c_c4:
    .double 0.50
c_one:
    .double 1.0
c_zero:
    .double 0.0

    .text
    .globl ni_flattening
    .type ni_flattening,@function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    # r8 = pointer to cell 0's record (q + 2*7*8)
    leaq    112(%rsi), %r8
    xorq    %rax, %rax        # i = 0
    movq    %rdx, %r9         # r9 = current flat pointer

.Lloop:
    # Load pressures at i-2, i-1, i, i+1, i+2
    movsd   -80(%r8), %xmm0   # p(i-2)
    movsd   -24(%r8), %xmm1   # p(i-1)
    movsd    32(%r8), %xmm2   # p(i)
    movsd    88(%r8), %xmm3   # p(i+1)
    movsd   144(%r8), %xmm4   # p(i+2)

    # d = abs(p(i+1) - p(i-1))
    movapd  %xmm3, %xmm5
    subsd   %xmm1, %xmm5
    movapd  %xmm5, %xmm6
    andpd   absmask(%rip), %xmm6   # xmm6 = d

    # denom = abs(p(i+2) - p(i-2)), clamped to minimum 1e-99
    movapd  %xmm4, %xmm7
    subsd   %xmm0, %xmm7
    andpd   absmask(%rip), %xmm7
    maxsd   c_min(%rip), %xmm7     # xmm7 = denom (clamped)

    # b = d / denom
    movapd  %xmm6, %xmm8
    divsd   %xmm7, %xmm8           # xmm8 = b

    # z = d / (gamma(i) * p(i))
    movsd   40(%r8), %xmm9         # gamma(i)
    mulsd   %xmm2, %xmm9           # gamma(i)*p(i)
    movapd  %xmm6, %xmm10
    divsd   %xmm9, %xmm10          # xmm10 = z

    # Compare vx(i+1) vs vx(i)
    movsd   8(%r8), %xmm11         # vx(i)
    movsd   64(%r8), %xmm12        # vx(i+1)
    comisd  %xmm11, %xmm12         # flags: xmm12 vs xmm11
    jb      .Lcompute              # if vx(i+1) < vx(i)

    # otherwise flat[i] = 1
    movsd   c_one(%rip), %xmm0
    jmp     .Lstore

.Lcompute:
    # t1 = clamp((0.85 - b)/0.10, 0, 1)
    movsd   c_c1(%rip), %xmm13
    subsd   %xmm8, %xmm13
    divsd   c_c2(%rip), %xmm13
    maxsd   c_zero(%rip), %xmm13
    minsd   c_one(%rip), %xmm13    # xmm13 = t1

    # t2 = min((0.75 - z)/0.50, 1)
    movsd   c_c3(%rip), %xmm14
    subsd   %xmm10, %xmm14
    divsd   c_c4(%rip), %xmm14
    minsd   c_one(%rip), %xmm14    # xmm14 = t2

    # flat = max(t1, t2), final cap at 1
    maxsd   %xmm14, %xmm13
    minsd   c_one(%rip), %xmm13
    movapd  %xmm13, %xmm0

.Lstore:
    movsd   %xmm0, (%r9)
    addq    $8, %r9
    addq    $56, %r8
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening
