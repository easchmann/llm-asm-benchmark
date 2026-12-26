# x86-64 Linux, AT&T syntax
# void spark_flattening(long n, const double *q, double *flat)
# System V calling convention: n in %rdi, q in %rsi, flat in %rdx

    .text
    .globl spark_flattening
    .type spark_flattening, @function

    .section .rodata
.LC_abs_mask:   .quad  0x7FFFFFFFFFFFFFFF   # mask to clear sign bit (abs)
.LC_eta:        .double 1e-99
.LC_085:        .double 0.85
.LC_010:        .double 0.10
.LC_075:        .double 0.75
.LC_050:        .double 0.50
.LC_one:        .double 1.0
.LC_zero:       .double 0.0
    .section .text

spark_flattening:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    # Allocate stack space for temporaries (we need up to 176 bytes)
    subq    $176, %rsp

    # Arguments
    movq    %rdi, %r14          # r14 = n
    movq    %rsi, %r15          # r15 = q
    movq    %rdx, %r12          # r12 = flat

    # Load constants into xmm registers
    movsd   .LC_abs_mask(%rip), %xmm14   # abs mask
    movsd   .LC_eta(%rip), %xmm13        # eta
    movsd   .LC_085(%rip), %xmm12        # 0.85
    movsd   .LC_010(%rip), %xmm11        # 0.10
    movsd   .LC_075(%rip), %xmm10        # 0.75
    movsd   .LC_050(%rip), %xmm9         # 0.50
    movsd   .LC_one(%rip), %xmm8         # 1.0
    movsd   .LC_zero(%rip), %xmm7        # 0.0

    # If n <= 0, return
    cmpq    $0, %r14
    jle     .Ldone

    # Loop over i = 0 to n-1
    xorl    %ebx, %ebx              # ebx = i

.Lloop:
    # Compute base offset for cell i in elements: 7*(i+3)
    # r13 = 7*(i+3)
    leaq    3(%rbx), %r13
    imulq   $7, %r13                 # r13 = 7*(i+3)
    # Now offset for field v of cell c is: r15 + (r13 + 7*(c-i))*8
    # For cell j relative to i: offset = r15 + (r13 + 7*(j-i))*8

    # We'll compute f_{i-1}, f_i, f_{i+1}
    # Store intermediate results on stack at fixed offsets from rsp
    # Stack layout (offset from rsp):
    # 0-7:   f_{i-1}
    # 8-15:  f_i
    # 16-23: f_{i+1}
    # We'll use other offsets for temporaries as needed

    # ---- j = i-1 ----
    # dp = |p[i] - p[i-2]|
    # p[i] is at cell i, field 4: offset = r13 + 7*(i-i) + 4 = r13+4
    # p[i-2] is at cell i-2, field 4: offset = r13 + 7*(i-2-i) + 4 = r13 - 10
    leaq    4(%r15,%r13), %rax
    leaq    -10(%r15,%r13), %rcx
    movsd   (%rax), %xmm0
    movsd   (%rcx), %xmm1
    subsd   %xmm1, %xmm0
    andpd   %xmm14, %xmm0            # dp
    movsd   %xmm0, 32(%rsp)          # save dp at rsp+32

    # dp2 = |p[i+1] - p[i-3]|
    # p[i+1] is at cell i+1, field 4: offset = r13 + 7*(i+1-i) + 4 = r13 + 11
    # p[i-3] is at cell i-3, field 4: offset = r13 + 7*(i-3-i) + 4 = r13 - 17
    leaq    11(%r15,%r13), %rax
    leaq    -17(%r15,%r13), %rcx
    movsd   (%rax), %xmm1
    movsd   (%rcx), %xmm2
    subsd   %xmm2, %xmm1
    andpd   %xmm14, %xmm1            # dp2
    movsd   %xmm1, 40(%rsp)          # save dp2 at rsp+40

    # b = dp / max(eta, dp2)
    movsd   40(%rsp), %xmm1          # dp2
    comisd  %xmm13, %xmm1            # compare dp2 with eta
    movsd   %xmm13, %xmm2            # default: eta
    jae     .Ljm1_max_use_dp2
    jmp     .Ljm1_b_calc
.Ljm1_max_use_dp2:
    movsd   40(%rsp), %xmm2          # use dp2
.Ljm1_b_calc:
    movsd   32(%rsp), %xmm1           # load dp
    divsd   %xmm2, %xmm1             # b = dp / max_val
    movsd   %xmm1, 48(%rsp)          # save b at rsp+48

    # Z = dp / (gamma[j] * p[j]) where j = i-1
    # gamma[i-1] is at cell i-1, field 5: offset = r13 + 7*(i-1-i) + 5 = r13 - 2
    # p[i-1] is at cell i-1, field 4: offset = r13 + 7*(i-1-i) + 4 = r13 - 3
    leaq    -2(%r15,%r13), %rax
    leaq    -3(%r15,%r13), %rcx
    movsd   (%rax), %xmm2     # gamma[i-1]
    movsd   (%rcx), %xmm3     # p[i-1]
    mulsd   %xmm3, %xmm2      # gamma * p
    movsd   32(%rsp), %xmm1   # load dp
    divsd   %xmm2, %xmm1      # Z
    movsd   %xmm1, 56(%rsp)   # save Z at rsp+56

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd   48(%rsp), %xmm1           # b
    subsd   %xmm1, %xmm12            # 0.85 - b
    divsd   %xmm11, %xmm12           # / 0.10
    minsd   %xmm8, %xmm12            # min(1, ...)
    maxsd   %xmm7, %xmm12            # max(0, ...) = a
    movsd   %xmm12, 64(%rsp)         # save a at rsp+64

    # z_part = min(1, (0.75 - Z) / 0.50)
    movsd   56(%rsp), %xmm1           # Z
    subsd   %xmm1, %xmm10            # 0.75 - Z
    divsd   %xmm9, %xmm10            # / 0.50
    minsd   %xmm8, %xmm10            # min(1, ...) = z_part
    movsd   %xmm10, 72(%rsp)         # save z_part at rsp+72

    # f_{i-1} = (u[i] < u[i-2]) ? max(a, z_part) : 1
    # u[i] is at cell i, field 1: offset = r13 + 1
    # u[i-2] is at cell i-2, field 1: offset = r13 + 7*(i-2-i) + 1 = r13 - 13
    leaq    1(%r15,%r13), %rax
    leaq    -13(%r15,%r13), %rcx
    movsd   (%rax), %xmm1      # u[i]
    movsd   (%rcx), %xmm2      # u[i-2]
    comisd  %xmm2, %xmm1       # compare u[i] with u[i-2]
    jb      .Ljm1_use_max      # if u[i] < u[i-2], use max
    movsd   %xmm8, 0(%rsp)     # f_{i-1} = 1
    jmp     .Ljm1_done
.Ljm1_use_max:
    movsd   64(%rsp), %xmm1    # a
    movsd   72(%rsp), %xmm2    # z_part
    maxsd   %xmm2, %xmm1       # max(a, z_part)
    movsd   %xmm1, 0(%rsp)     # f_{i-1}
.Ljm1_done:

    # ---- j = i ----
    # dp = |p[i+1] - p[i-1]|
    # p[i+1] is at cell i+1, field 4: offset = r13 + 7*(i+1-i) + 4 = r13 + 11
    # p[i-1] is at cell i-1, field 4: offset = r13 + 7*(i-1-i) + 4 = r13 - 3
    leaq    11(%r15,%r13), %rax
    leaq    -3(%r15,%r13), %rcx
    movsd   (%rax), %xmm0
    movsd   (%rcx), %xmm1
    subsd   %xmm1, %xmm0
    andpd   %xmm14, %xmm0      # dp
    movsd   %xmm0, 80(%rsp)    # save dp at rsp+80

    # dp2 = |p[i+2] - p[i-2]|
    # p[i+2] is at cell i+2, field 4: offset = r13 + 7*(i+2-i) + 4 = r13 + 18
    # p[i-2] is at cell i-2, field 4: offset = r13 + 7*(i-2-i) + 4 = r13 - 10
    leaq    18(%r15,%r13), %rax
    leaq    -10(%r15,%r13), %rcx
    movsd   (%rax), %xmm1
    movsd   (%rcx), %xmm2
    subsd   %xmm2, %xmm1
    andpd   %xmm14, %xmm1      # dp2
    movsd   %xmm1, 88(%rsp)    # save dp2 at rsp+88

    # b = dp / max(eta, dp2)
    movsd   88(%rsp), %xmm1    # dp2
    comisd  %xmm13, %xmm1
    movsd   %xmm13, %xmm2      # default eta
    jae     .Lj0_max_use_dp2
    jmp     .Lj0_b_calc
.Lj0_max_use_dp2:
    movsd   88(%rsp), %xmm2
.Lj0_b_calc:
    movsd   80(%rsp), %xmm1    # dp
    divsd   %xmm2, %xmm1       # b
    movsd   %xmm1, 96(%rsp)    # save b

    # Z = dp / (gamma[i] * p[i])
    # gamma[i] is at cell i, field 5: offset = r13 + 5
    # p[i] is at cell i, field 4: offset = r13 + 4
    leaq    5(%r15,%r13), %rax
    leaq    4(%r15,%r13), %rcx
    movsd   (%rax), %xmm2      # gamma[i]
    movsd   (%rcx), %xmm3      # p[i]
    mulsd   %xmm3, %xmm2
    movsd   80(%rsp), %xmm1    # dp
    divsd   %xmm2, %xmm1       # Z
    movsd   %xmm1, 104(%rsp)   # save Z

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd   96(%rsp), %xmm1    # b
    subsd   %xmm1, %xmm12
    divsd   %xmm11, %xmm12
    minsd   %xmm8, %xmm12
    maxsd   %xmm7, %xmm12      # a
    movsd   %xmm12, 112(%rsp)  # save a

    # z_part = min(1, (0.75 - Z) / 0.50)
    movsd   104(%rsp), %xmm1   # Z
    subsd   %xmm1, %xmm10
    divsd   %xmm9, %xmm10
    minsd   %xmm8, %xmm10      # z_part
    movsd   %xmm10, 120(%rsp)  # save z_part

    # f_i = (u[i+1] < u[i-1]) ? max(a, z_part) : 1
    # u[i+1] is at cell i+1, field 1: offset = r13 + 7*(i+1-i) + 1 = r13 + 8
    # u[i-1] is at cell i-1, field 1: offset = r13 + 7*(i-1-i) + 1 = r13 - 6
    leaq    8(%r15,%r13), %rax
    leaq    -6(%r15,%r13), %rcx
    movsd   (%rax), %xmm1      # u[i+1]
    movsd   (%rcx), %xmm2      # u[i-1]
    comisd  %xmm2, %xmm1
    jb      .Lj0_use_max
    movsd   %xmm8, 8(%rsp)     # f_i = 1
    jmp     .Lj0_done
.Lj0_use_max:
    movsd   112(%rsp), %xmm1   # a
    movsd   120(%rsp), %xmm2   # z_part
    maxsd   %xmm2, %xmm1
    movsd   %xmm1, 8(%rsp)     # f_i
.Lj0_done:

    # ---- j = i+1 ----
    # dp = |p[i+2] - p[i]|
    # p[i+2] is at cell i+2, field 4: offset = r13 + 7*(i+2-i) + 4 = r13 + 18
    # p[i] is at cell i, field 4: offset = r13 + 4
    leaq    18(%r15,%r13), %rax
    leaq    4(%r15,%r13), %rcx
    movsd   (%rax), %xmm0
    movsd   (%rcx), %xmm1
    subsd   %xmm1, %xmm0
    andpd   %xmm14, %xmm0      # dp
    movsd   %xmm0, 128(%rsp)   # save dp at rsp+128

    # dp2 = |p[i+3] - p[i-1]|
    # p[i+3] is at cell i+3, field 4: offset = r13 + 7*(i+3-i) + 4 = r13 + 25
    # p[i-1] is at cell i-1, field 4: offset = r13 + 7*(i-1-i) + 4 = r13 - 3
    leaq    25(%r15,%r13), %rax
    leaq    -3(%r15,%r13), %rcx
    movsd   (%rax), %xmm1
    movsd   (%rcx), %xmm2
    subsd   %xmm2, %xmm1
    andpd   %xmm14, %xmm1      # dp2
    movsd   %xmm1, 136(%rsp)   # save dp2 at rsp+136

    # b = dp / max(eta, dp2)
    movsd   136(%rsp), %xmm1   # dp2
    comisd  %xmm13, %xmm1
    movsd   %xmm13, %xmm2
    jae     .Ljp1_max_use_dp2
    jmp     .Ljp1_b_calc
.Ljp1_max_use_dp2:
    movsd   136(%rsp), %xmm2
.Ljp1_b_calc:
    movsd   128(%rsp), %xmm1   # dp
    divsd   %xmm2, %xmm1       # b
    movsd   %xmm1, 144(%rsp)   # save b at rsp+144

    # Z = dp / (gamma[i+1] * p[i+1])
    # gamma[i+1] is at cell i+1, field 5: offset = r13 + 7*(i+1-i) + 5 = r13 + 12
    # p[i+1] is at cell i+1, field 4: offset = r13 + 7*(i+1-i) + 4 = r13 + 11
    leaq    12(%r15,%r13), %rax
    leaq    11(%r15,%r13), %rcx
    movsd   (%rax), %xmm2      # gamma[i+1]
    movsd   (%rcx), %xmm3      # p[i+1]
    mulsd   %xmm3, %xmm2
    movsd   128(%rsp), %xmm1   # dp
    divsd   %xmm2, %xmm1       # Z
    movsd   %xmm1, 152(%rsp)   # save Z at rsp+152

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd   144(%rsp), %xmm1   # b
    subsd   %xmm1, %xmm12
    divsd   %xmm11, %xmm12
    minsd   %xmm8, %xmm12
    maxsd   %xmm7, %xmm12      # a
    movsd   %xmm12, 160(%rsp)  # save a at rsp+160

    # z_part = min(1, (0.75 - Z) / 0.50)
    movsd   152(%rsp), %xmm1   # Z
    subsd   %xmm1, %xmm10
    divsd   %xmm9, %xmm10
    minsd   %xmm8, %xmm10      # z_part
    movsd   %xmm10, 168(%rsp)  # save z_part at rsp+168 (but we only have 176 bytes, so this is at 168, OK)

    # f_{i+1} = (u[i+2] < u[i]) ? max(a, z_part) : 1
    # u[i+2] is at cell i+2, field 1: offset = r13 + 7*(i+2-i) + 1 = r13 + 15
    # u[i] is at cell i, field 1: offset = r13 + 1
    leaq    15(%r15,%r13), %rax
    leaq    1(%r15,%r13), %rcx
    movsd   (%rax), %xmm1      # u[i+2]
    movsd   (%rcx), %xmm2      # u[i]
    comisd  %xmm2, %xmm1
    jb      .Ljp1_use_max
    movsd   %xmm8, 16(%rsp)    # f_{i+1} = 1
    jmp     .Ljp1_done
.Ljp1_use_max:
    movsd   160(%rsp), %xmm1   # a
    movsd   168(%rsp), %xmm2   # z_part
    maxsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%rsp)    # f_{i+1}
.Ljp1_done:

    # flat[i] = min(f_{i-1}, f_i, f_{i+1})
    movsd   0(%rsp), %xmm0     # f_{i-1}
    movsd   8(%rsp), %xmm1     # f_i
    minsd   %xmm1, %xmm0
    movsd   16(%rsp), %xmm1    # f_{i+1}
    minsd   %xmm1, %xmm0

    movsd   %xmm0, (%r12,%rbx,8)    # flat[i] = result

    # Next iteration
    addq    $1, %rbx
    cmpq    %r14, %rbx
    jl      .Lloop

.Ldone:
    addq    $176, %rsp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size spark_flattening, .-spark_flattening
