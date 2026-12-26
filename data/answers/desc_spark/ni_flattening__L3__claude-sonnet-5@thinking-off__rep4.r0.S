.text
.globl ni_flattening
.type ni_flattening,@function

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx            # i = 0

    movsd   .Lc1e99(%rip), %xmm10    # 1e-99
    movsd   .Lc085(%rip), %xmm11     # 0.85
    movsd   .Lc010(%rip), %xmm12     # 0.10
    movsd   .Lc075(%rip), %xmm13     # 0.75
    movsd   .Lc050(%rip), %xmm14     # 0.50
    movsd   .Lc1(%rip), %xmm15       # 1.0
    xorpd   %xmm9, %xmm9             # 0.0

.Lloop:
    # cell index i = rcx
    # addresses: base = rsi + 7*8*(i+2)
    movq    %rcx, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    leaq    (%rsi, %rax), %r8        # pointer to cell i (base for i)

    # pressure of i-2, i-1, i, i+1, i+2
    movsd   -112(%r8), %xmm0     # p(i-2) = base - 2*56
    movsd   -56(%r8), %xmm1      # p(i-1)
    movsd   (%r8), %xmm2         # p(i)
    movsd   56(%r8), %xmm3       # p(i+1)
    movsd   112(%r8), %xmm4      # p(i+2)

    # offsets: density=0, vx=8, vy=16, vz=24, pressure=32, gamma=40, ie=48
    movsd   32(%r8), %xmm2        # p(i) pressure (reload properly)
    movsd   -24(%r8), %xmm1       # p(i-1) pressure = base-56+32
    movsd   88(%r8), %xmm3        # p(i+1) pressure = base+56+32
    movsd   -80(%r8), %xmm0       # p(i-2) pressure = base-112+32
    movsd   144(%r8), %xmm4       # p(i+2) pressure = base+112+32

    # d = |p(i+1) - p(i-1)|
    subsd   %xmm1, %xmm3
    andpd   .Labsmask(%rip), %xmm3
    movapd  %xmm3, %xmm5          # xmm5 = d

    # denom = |p(i+2) - p(i-2)|, clamp to >=1e-99
    subsd   %xmm0, %xmm4
    andpd   .Labsmask(%rip), %xmm4
    maxsd   %xmm10, %xmm4          # xmm4 = max(denom, 1e-99)

    # b = d / denom
    movapd  %xmm5, %xmm6
    divsd   %xmm4, %xmm6           # xmm6 = b

    # z = d / (gamma * p(i))
    movsd   40(%r8), %xmm7         # gamma(i)
    mulsd   %xmm2, %xmm7           # gamma*p(i)
    movapd  %xmm5, %xmm8
    divsd   %xmm7, %xmm8           # xmm8 = z

    # term1 = clamp((0.85 - b)/0.10, 0, 1)
    movapd  %xmm11, %xmm0
    subsd   %xmm6, %xmm0           # 0.85 - b
    divsd   %xmm12, %xmm0          # /0.10
    maxsd   %xmm9, %xmm0           # clamp low 0
    minsd   %xmm15, %xmm0          # clamp high 1

    # term2 = min((0.75 - z)/0.50, 1)
    movapd  %xmm13, %xmm1
    subsd   %xmm8, %xmm1           # 0.75 - z
    divsd   %xmm14, %xmm1          # /0.50
    minsd   %xmm15, %xmm1          # cap at 1

    # result_candidate = max(term1, term2), then min with 1
    maxsd   %xmm1, %xmm0
    minsd   %xmm15, %xmm0

    # compare vx(i+1) < vx(i)
    movsd   8(%r8), %xmm1          # vx(i)
    movsd   64(%r8), %xmm2         # vx(i+1)
    comisd  %xmm1, %xmm2           # compare vx(i+1) vs vx(i); sets flags for xmm2 < xmm1
    jb      .Lstore_computed

    # otherwise flat[i] = 1.0
    movapd  %xmm15, %xmm0

.Lstore_computed:
    movsd   %xmm0, (%rdx, %rcx, 8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 8
.Lc1e99:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lc075:
    .double 0.75
.Lc050:
    .double 0.50
.Lc1:
    .double 1.0
