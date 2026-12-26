# void ni_flattening(long n, const double *q, double *flat)
# q: cell i at offset 7*(i+2)*8 bytes, fields: rho,u,v,w,p,gamma,e
# flat[i] for 0 <= i < n
#
# Delta p_i = |p_{i+1} - p_{i-1}|
# b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|), eta=1e-99
# Z_i = Delta p_i / (gamma_i * p_i)
# a_i = max(0, min(1, (0.85 - b_i)/0.10))
# f_i = max(a_i, min(1,(0.75 - Z_i)/0.50)) if u_{i+1} < u_i else 1
# flat_i = f_i

    .globl ni_flattening
    .text
    .p2align 4

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdx
    cmpq    $1, %rdi
    jl      .Ldone

    # load constants into xmm registers
    movsd   .Leta(%rip), %xmm8        # eta = 1e-99
    movsd   .Lone(%rip), %xmm9        # 1.0
    movsd   .Lzero(%rip), %xmm10      # 0.0
    movsd   .Linvpt10(%rip), %xmm11   # 1/0.10
    movsd   .Linvpt50(%rip), %xmm12   # 1/0.50
    movsd   .Lpt85(%rip), %xmm13      # 0.85
    movsd   .Lpt75(%rip), %xmm14      # 0.75

    xorq    %rcx, %rcx                # i = 0

.Lloop:
    # cell index base: (i+2)*7 doubles, each double 8 bytes -> offset (i+2)*56
    # compute pointer to cell i's base: q + (i+2)*56
    movq    %rcx, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    addq    %rsi, %rax
    # rax = &q[cell i], field offsets: rho=0,u=8,v=16,w=24,p=32,gamma=40,e=48

    # pointers for i-2, i-1, i+1, i+2 pressures and u
    # cell i-2: rax - 2*56 = rax - 112
    # cell i-1: rax - 56
    # cell i+1: rax + 56
    # cell i+2: rax + 112

    movsd   32(%rax), %xmm1           # p_i
    movsd   40(%rax), %xmm2           # gamma_i
    movsd   8(%rax), %xmm3            # u_i

    movsd   -112(%rax), %xmm4         # p_{i-2}
    movsd   -56(%rax), %xmm5          # p_{i-1}
    movsd   56(%rax), %xmm6           # p_{i+1}
    movsd   112(%rax), %xmm7          # p_{i+2}
    movsd   56+8(%rax), %xmm0         # u_{i+1}

    # Delta p = |p_{i+1} - p_{i-1}|
    movsd   %xmm6, %xmm15
    subsd   %xmm5, %xmm15
    andpd   .Labsmask(%rip), %xmm15   # xmm15 = Delta p

    # denom2 = |p_{i+2} - p_{i-2}|
    subsd   %xmm4, %xmm7
    andpd   .Labsmask(%rip), %xmm7    # xmm7 = |p_{i+2}-p_{i-2}|
    maxsd   %xmm8, %xmm7              # max(eta, ...)

    # b = Delta p / denom2
    movsd   %xmm15, %xmm4
    divsd   %xmm7, %xmm4              # xmm4 = b

    # Z = Delta p / (gamma * p)
    mulsd   %xmm1, %xmm2               # xmm2 = gamma*p
    movsd   %xmm15, %xmm5
    divsd   %xmm2, %xmm5               # xmm5 = Z

    # a = max(0, min(1, (0.85 - b)*10))
    movsd   %xmm13, %xmm6
    subsd   %xmm4, %xmm6               # 0.85 - b
    mulsd   %xmm11, %xmm6              # *(1/0.10)
    minsd   %xmm9, %xmm6               # min(1, .)
    maxsd   %xmm10, %xmm6              # max(0, .)  -> a

    # fval = max(a, min(1, (0.75 - Z)*2))
    movsd   %xmm14, %xmm7
    subsd   %xmm5, %xmm7                # 0.75 - Z
    mulsd   %xmm12, %xmm7               # *(1/0.50)
    minsd   %xmm9, %xmm7                # min(1, .)
    maxsd   %xmm6, %xmm7                # max(a, .) -> fval

    # compare u_{i+1} < u_i ?
    comisd  %xmm3, %xmm0               # compare u_{i+1}(xmm0) with u_i(xmm3)
    jb      .Luse_fval                 # u_{i+1} < u_i -> use fval

    # otherwise use 1.0
    movsd   %xmm9, %xmm7

.Luse_fval:
    movsd   %xmm7, (%rdx, %rcx, 8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .section .rodata
    .p2align 4
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .p2align 3
.Leta:
    .double 1e-99
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Linvpt10:
    .double 10.0
.Linvpt50:
    .double 2.0
.Lpt85:
    .double 0.85
.Lpt75:
    .double 0.75
