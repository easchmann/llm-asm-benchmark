    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # Arguments:
    #   rdi = n
    #   rsi = q
    #   rdx = flat
    #
    # regs:
    #   rcx = loop index
    #   xmm0 = d1, xmm1 = d2, xmm2 = b, xmm3 = z
    #   xmm4 = a, xmm5 = f, xmm6 = temp

    test rdi, rdi
    jle  .Ldone               # if n <= 0, return

    # Initialize constants
    xorps %xmm6, %xmm6        # zero
    movss .Lconst_1e99(%rip), %xmm1  # 1e-99
    movss .Lconst_085(%rip), %xmm4   # 0.85
    movss .Lconst_010(%rip), %xmm2   # 0.10
    movss .Lconst_075(%rip), %xmm3   # 0.75
    movss .Lconst_050(%rip), %xmm5   # 0.50

    xor   rcx, rcx            # i = 0

.Lloop:
    # Compute addresses for q access
    # cell i-2: q[7*(i) + v]  (since q[7*(cell+2)])
    lea   (,%rcx,8), %rax     # rcx * 8
    sub   $16, %rax           # (i-2)*8
    lea   (%rsi,%rax,1), %r8  # &q[(i-2)*7] actually but we'll adjust below
    # Actually q pointer layout: q[7*(i+2) + v]
    # So for cell index c, address = q + 7*(c+2)*8 bytes (since each double is 8)
    # Let's compute directly:
    # c = i-2: offset = 7*(i)*8 = 56*i
    # c = i-1: offset = 7*(i+1)*8 = 56*i + 56
    # c = i  : offset = 7*(i+2)*8 = 56*i + 112
    # c = i+1: offset = 7*(i+3)*8 = 56*i + 168
    # c = i+2: offset = 7*(i+4)*8 = 56*i + 224

    # We'll load pressure (offset 4) and x-vel (offset 1) and gamma (offset 5)

    # Compute base offset = 56*i
    imul  $56, rcx, %rax
    lea   (%rsi,%rax), %r8    # &q[7*(i+2)] 

    # Load pressures
    movsd  32(%r8), %xmm0     # p[i-2] (offset 4*8=32 from base)
    movsd  88(%r8), %xmm1     # p[i-1] (offset (7*8+4*8)=56+32=88)
    movsd  144(%r8), %xmm2    # p[i]   (offset (14*8+4*8)=112+32=144)
    movsd  200(%r8), %xmm3    # p[i+1] (offset (21*8+4*8)=168+32=200)
    movsd  256(%r8), %xmm4    # p[i+2] (offset (28*8+4*8)=224+32=256)

    # Compute d1 = |p[i+1] - p[i-1]|
    subsd  %xmm1, %xmm3       # p[i+1] - p[i-1]
    andpd  .Lmask_abs(%rip), %xmm3   # absolute value
    movapd %xmm3, %xmm0       # d1 in xmm0

    # Compute d2 = |p[i+2] - p[i-2]|
    subsd  %xmm0, %xmm4       # wait, we overwrote xmm0; need to redo
    # Actually let's recompute properly:
    # We have p[i+2] in xmm4, p[i-2] in xmm0 (but we overwrote it)
    # Let's reload p[i-2] and p[i+2]
    movsd  32(%r8), %xmm0     # p[i-2]
    movsd  256(%r8), %xmm4    # p[i+2]
    subsd  %xmm0, %xmm4       # p[i+2] - p[i-2]
    andpd  .Lmask_abs(%rip), %xmm4   # absolute
    movapd %xmm4, %xmm1       # d2 in xmm1

    # b = d1 / max(d2, 1e-99)
    movss  .Lconst_1e99(%rip), %xmm2   # 1e-99
    maxsd  %xmm1, %xmm2       # max(d2, 1e-99)
    movapd %xmm0, %xmm4       # d1
    divsd  %xmm2, %xmm4       # d1 / max(d2, 1e-99) -> b in xmm4

    # z = d1 / (gamma[i] * p[i])
    # gamma[i] is at offset 5*8 = 40 from base
    movsd  40(%r8), %xmm5     # gamma[i]
    mulsd  144(%r8), %xmm5    # gamma[i] * p[i]
    movapd %xmm0, %xmm3       # d1
    divsd  %xmm5, %xmm3       # z in xmm3

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movss  .Lconst_085(%rip), %xmm1   # 0.85
    subsd  %xmm4, %xmm1       # 0.85 - b
    divsd  .Lconst_010(%rip), %xmm1   # (0.85 - b)/0.10
    # clamp to [0,1]
    xorps  %xmm2, %xmm2       # 0.0
    maxsd  %xmm2, %xmm1       # max(0, ...)
    movsd  .Lconst_100(%rip), %xmm2   # 1.0
    minsd  %xmm2, %xmm1       # min(1, ...) -> a in xmm1

    # f = 1
    movsd  .Lconst_100(%rip), %xmm6   # 1.0

    # Compare u[i+1] < u[i]
    # u[i] at offset 1*8=8, u[i+1] at offset 7*8+1*8=56+8=64
    movsd  8(%r8), %xmm5      # u[i]
    movsd  64(%r8), %xmm0     # u[i+1]
    comisd %xmm5, %xmm0       # compare u[i+1] with u[i]
    jae    .Lno_update       # if u[i+1] >= u[i], skip

    # f := max(a, min(1, (0.75 - z) / 0.50))
    movss  .Lconst_075(%rip), %xmm2   # 0.75
    subsd  %xmm3, %xmm2       # 0.75 - z
    divsd  .Lconst_050(%rip), %xmm2   # (0.75 - z)/0.50
    # min(1, ...)
    movsd  .Lconst_100(%rip), %xmm0   # 1.0
    minsd  %xmm0, %xmm2       # min(1, ...)
    # max(a, ...)
    maxsd  %xmm1, %xmm2       # max(a, min(...))
    movapd %xmm2, %xmm6       # f = result

.Lno_update:
    # flat[i] = min(1, f)
    movsd  .Lconst_100(%rip), %xmm0   # 1.0
    minsd  %xmm0, %xmm6       # min(1, f)
    movsd  %xmm6, (%rdx,%rcx,8)   # store to flat[i]

    inc    rcx
    cmp    rdi, rcx
    jl     .Lloop

.Ldone:
    ret

    .section .rodata
    .align 16
.Lconst_1e99: .double 1e-99
.Lconst_085:  .double 0.85
.Lconst_010:  .double 0.10
.Lconst_075:  .double 0.75
.Lconst_050:  .double 0.50
.Lconst_100:  .double 1.0
.Lmask_abs:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .size ni_flattening, .-ni_flattening
