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
    # Compute base offset for cell i: 7*(i+3)
    movq    %rbx, %r13
    leaq    3(%r13), %r13
    imulq   $7, %r13                 # r13 = 7*(i+3)

    # We'll compute f_{i-1}, f_i, f_{i+1} and store them on stack
    # Stack layout (offsets from rsp after pushes):
    # rsp+8:  f_{i-1}
    # rsp+16: f_i
    # rsp+24: f_{i+1}

    # ---- j = i-1 ----
    # p[j+1] = p[i]      -> offset r13 + 4
    # p[j-1] = p[i-2]    -> offset r13 - 10
    # p[j+2] = p[i+1]    -> offset r13 + 11
    # p[j-2] = p[i-3]    -> offset r13 - 17
    # gamma[j] = gamma[i-1] -> offset r13 - 2
    # p[j] = p[i-1]       -> offset r13 - 3
    # u[j+1] = u[i]       -> offset r13 + 1
    # u[j-1] = u[i-2]     -> offset r13 - 13

    movsd   4(%r15,%r13), %xmm0      # p[i]
    movsd   -10(%r15,%r13), %xmm1    # p[i-2]
    movsd   11(%r15,%r13), %xmm2     # p[i+1]
    movsd   -17(%r15,%r13), %xmm3    # p[i-3]
    movsd   -2(%r15,%r13), %xmm4     # gamma[i-1]
    movsd   -3(%r15,%r13), %xmm5     # p[i-1]
    movsd   1(%r15,%r13), %xmm6      # u[i]
    movsd   -13(%r15,%r13), %xmm6    # u[i-2] -> wait, this overwrites. Let me fix.

    # Let me redo with proper register usage
    # I'll compute each f value and store to stack

    # For j = i-1:
    # dp = |p[i] - p[i-2]|
    movsd   4(%r15,%r13), %xmm0      # p[i]
    movsd   -10(%r15,%r13), %xmm1    # p[i-2]
    subsd   %xmm1, %xmm0
    andpd   %xmm14, %xmm0            # dp in xmm0

    # dp2 = |p[i+1] - p[i-3]|
    movsd   11(%r15,%r13), %xmm1     # p[i+1]
    movsd   -17(%r15,%r13), %xmm2    # p[i-3]
    subsd   %xmm2, %xmm1
    andpd   %xmm14, %xmm1            # dp2 in xmm1

    # b = dp / max(eta, dp2)
    # max(eta, dp2): compare dp2 with eta
    comisd  %xmm13, %xmm1            # compare dp2 (xmm1) with eta (xmm13)
    # if dp2 >= eta, use dp2; else use eta
    movsd   %xmm13, %xmm2            # xmm2 = eta (default)
    jae     .Ljm1_use_dp2
    jmp     .Ljm1_b_done
.Ljm1_use_dp2:
    movsd   %xmm1, %xmm2            # xmm2 = dp2
.Ljm1_b_done:
    divsd   %xmm2, %xmm0             # xmm0 = b

    # Z = dp / (gamma * p[j]) where p[j] = p[i-1], gamma[j] = gamma[i-1]
    # Need dp again, but we lost it. Let me save dp to stack first.
    # Actually, let me restructure: save dp to a temp location

    # Let me use a different approach: save intermediate values on stack
    # Use rsp+8 through rsp+104 for temporaries

    # For j=i-1:
    # Save dp to rsp+8
    # Recompute or save earlier

    # Let me just use stack for all temporaries

    # j = i-1 computation:
    movsd   4(%r15,%r13), %xmm0      # p[i]
    movsd   -10(%r15,%r13), %xmm1    # p[i-2]
    subsd   %xmm1, %xmm0
    andpd   %xmm14, %xmm0            # dp
    movsd   %xmm0, 8(%rsp)           # save dp at rsp+8

    movsd   11(%r15,%r13), %xmm1     # p[i+1]
    movsd   -17(%r15,%r13), %xmm2    # p[i-3]
    subsd   %xmm2, %xmm1
    andpd   %xmm14, %xmm1            # dp2
    movsd   %xmm1, 16(%rsp)          # save dp2 at rsp+16

    # b = dp / max(eta, dp2)
    movsd   16(%rsp), %xmm1          # load dp2
    comisd  %xmm13, %xmm1            # compare dp2 with eta
    movsd   %xmm13, %xmm2            # default: eta
    jae     .Ljm1_max_use_dp2
    jmp     .Ljm1_b_calc
.Ljm1_max_use_dp2:
    movsd   16(%rsp), %xmm2          # use dp2
.Ljm1_b_calc:
    movsd   8(%rsp), %xmm1           # load dp
    divsd   %xmm2, %xmm1             # b = dp / max_val
    movsd   %xmm1, 24(%rsp)          # save b at rsp+24

    # Z = dp / (gamma[j] * p[j]) = dp / (gamma[i-1] * p[i-1])
    movsd   -2(%r15,%r13), %xmm2     # gamma[i-1]
    movsd   -3(%r15,%r13), %xmm3     # p[i-1]
    mulsd   %xmm3, %xmm2             # gamma * p
    movsd   8(%rsp), %xmm1           # load dp
    divsd   %xmm2, %xmm1             # Z
    movsd   %xmm1, 32(%rsp)          # save Z at rsp+32

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd   24(%rsp), %xmm1          # b
    subsd   %xmm1, %xmm12            # 0.85 - b
    divsd   %xmm11, %xmm12           # / 0.10
    minsd   %xmm8, %xmm12            # min(1, ...)
    maxsd   %xmm7, %xmm12            # max(0, ...) = a
    movsd   %xmm12, 40(%rsp)         # save a at rsp+40

    # z_part = min(1, (0.75 - Z) / 0.50)
    movsd   32(%rsp), %xmm1          # Z
    subsd   %xmm1, %xmm10            # 0.75 - Z
    divsd   %xmm9, %xmm10            # / 0.50
    minsd   %xmm8, %xmm10            # min(1, ...) = z_part
    movsd   %xmm10, 48(%rsp)         # save z_part at rsp+48

    # f_{i-1} = (u[i] < u[i-2]) ? max(a, z_part) : 1
    movsd   1(%r15,%r13), %xmm1      # u[i]
    movsd   -13(%r15,%r13), %xmm2    # u[i-2]
    comisd  %xmm2, %xmm1             # compare u[i] with u[i-2]
    jb      .Ljm1_use_max            # if u[i] < u[i-2], use max
    movsd   %xmm8, 56(%rsp)          # f_{i-1} = 1
    jmp     .Ljm1_done
.Ljm1_use_max:
    movsd   40(%rsp), %xmm1          # a
    movsd   48(%rsp), %xmm2          # z_part
    maxsd   %xmm2, %xmm1             # max(a, z_part)
    movsd   %xmm1, 56(%rsp)          # f_{i-1}
.Ljm1_done:

    # ---- j = i ----
    # p[j+1] = p[i+1]    -> r13 + 11
    # p[j-1] = p[i-1]    -> r13 - 3
    # p[j+2] = p[i+2]    -> r13 + 18
    # p[j-2] = p[i-2]    -> r13 - 10
    # gamma[j] = gamma[i] -> r13 + 5
    # p[j] = p[i]         -> r13 + 4
    # u[j+1] = u[i+1]     -> r13 + 8
    # u[j-1] = u[i-1]     -> r13 - 6

    movsd   11(%r15,%r13), %xmm0     # p[i+1]
    movsd   -3(%r15,%r13), %xmm1     # p[i-1]
    subsd   %xmm1, %xmm0
    andpd   %xmm14, %xmm0            # dp
    movsd   %xmm0, 64(%rsp)          # save dp at rsp+64

    movsd   18(%r15,%r13), %xmm1     # p[i+2]
    movsd   -10(%r15,%r13), %xmm2    # p[i-2]
    subsd   %xmm2, %xmm1
    andpd   %xmm14, %xmm1            # dp2
    movsd   %xmm1, 72(%rsp)          # save dp2 at rsp+72

    # b = dp / max(eta, dp2)
    movsd   72(%rsp), %xmm1          # dp2
    comisd  %xmm13, %xmm1
    movsd   %xmm13, %xmm2            # default eta
    jae     .Lj0_max_use_dp2
    jmp     .Lj0_b_calc
.Lj0_max_use_dp2:
    movsd   72(%rsp), %xmm2
.Lj0_b_calc:
    movsd   64(%rsp), %xmm1          # dp
    divsd   %xmm2, %xmm1             # b
    movsd   %xmm1, 80(%rsp)          # save b

    # Z = dp / (gamma[i] * p[i])
    movsd   5(%r15,%r13), %xmm2      # gamma[i]
    movsd   4(%r15,%r13), %xmm3      # p[i]
    mulsd   %xmm3, %xmm2
    movsd   64(%rsp), %xmm1          # dp
    divsd   %xmm2, %xmm1             # Z
    movsd   %xmm1, 88(%rsp)          # save Z

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd   80(%rsp), %xmm1          # b
    subsd   %xmm1, %xmm12            # 0.85 - b
    divsd   %xmm11, %xmm12
    minsd   %xmm8, %xmm12
    maxsd   %xmm7, %xmm12            # a
    movsd   %xmm12, 96(%rsp)         # save a

    # z_part = min(1, (0.75 - Z) / 0.50)
    movsd   88(%rsp), %xmm1          # Z
    subsd   %xmm1, %xmm10            # 0.75 - Z
    divsd   %xmm9, %xmm10
    minsd   %xmm8, %xmm10            # z_part
    movsd   %xmm10, 104(%rsp)        # save z_part

    # f_i = (u[i+1] < u[i-1]) ? max(a, z_part) : 1
    movsd   8(%r15,%r13), %xmm1      # u[i+1]
    movsd   -6(%r15,%r13), %xmm2     # u[i-1]
    comisd  %xmm2, %xmm1
    jb      .Lj0_use_max
    movsd   %xmm8, 112(%rsp)         # f_i = 1
    jmp     .Lj0_done
.Lj0_use_max:
    movsd   96(%rsp), %xmm1          # a
    movsd   104(%rsp), %xmm2         # z_part
    maxsd   %xmm2, %xmm1
    movsd   %xmm1, 112(%rsp)
.Lj0_done:

    # ---- j = i+1 ----
    # p[j+1] = p[i+2]    -> r13 + 18
    # p[j-1] = p[i]      -> r13 + 4
    # p[j+2] = p[i+3]    -> r13 + 25
    # p[j-2] = p[i-1]    -> r13 - 3
    # gamma[j] = gamma[i+1] -> r13 + 12
    # p[j] = p[i+1]       -> r13 + 11
    # u[j+1] = u[i+2]     -> r13 + 15
    # u[j-1] = u[i]       -> r13 + 1

    movsd   18(%r15,%r13), %xmm0     # p[i+2]
    movsd   4(%r15,%r13), %xmm1      # p[i]
    subsd   %xmm1, %xmm0
    andpd   %xmm14, %xmm0            # dp
    movsd   %xmm0, 120(%rsp)         # save dp

    movsd   25(%r15,%r13), %xmm1     # p[i+3]
    movsd   -3(%r15,%r13), %xmm2     # p[i-1]
    subsd   %xmm2, %xmm1
    andpd   %xmm14, %xmm1            # dp2
    movsd   %xmm1, 128(%rsp)         # save dp2

    # b = dp / max(eta, dp2)
    movsd   128(%rsp), %xmm1         # dp2
    comisd  %xmm13, %xmm1
    movsd   %xmm13, %xmm2
    jae     .Ljp1_max_use_dp2
    jmp     .Ljp1_b_calc
.Ljp1_max_use_dp2:
    movsd   128(%rsp), %xmm2
.Ljp1_b_calc:
    movsd   120(%rsp), %xmm1         # dp
    divsd   %xmm2, %xmm1             # b
    movsd   %xmm1, 136(%rsp)         # save b

    # Z = dp / (gamma[i+1] * p[i+1])
    movsd   12(%r15,%r13), %xmm2     # gamma[i+1]
    movsd   11(%r15,%r13), %xmm3     # p[i+1]
    mulsd   %xmm3, %xmm2
    movsd   120(%rsp), %xmm1         # dp
    divsd   %xmm2, %xmm1             # Z
    movsd   %xmm1, 144(%rsp)         # save Z

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd   136(%rsp), %xmm1         # b
    subsd   %xmm1, %xmm12
    divsd   %xmm11, %xmm12
    minsd   %xmm8, %xmm12
    maxsd   %xmm7, %xmm12            # a
    movsd   %xmm12, 152(%rsp)        # save a

    # z_part = min(1, (0.75 - Z) / 0.50)
    movsd   144(%rsp), %xmm1         # Z
    subsd   %xmm1, %xmm10
    divsd   %xmm9, %xmm10
    minsd   %xmm8, %xmm10            # z_part
    movsd   %xmm10, 160(%rsp)        # save z_part

    # f_{i+1} = (u[i+2] < u[i]) ? max(a, z_part) : 1
    movsd   15(%r15,%r13), %xmm1     # u[i+2]
    movsd   1(%r15,%r13), %xmm2      # u[i]
    comisd  %xmm2, %xmm1
    jb      .Ljp1_use_max
    movsd   %xmm8, 168(%rsp)         # f_{i+1} = 1
    jmp     .Ljp1_done
.Ljp1_use_max:
    movsd   152(%rsp), %xmm1         # a
    movsd   160(%rsp), %xmm2         # z_part
    maxsd   %xmm2, %xmm1
    movsd   %xmm1, 168(%rsp)
.Ljp1_done:

    # flat[i] = min(f_{i-1}, f_i, f_{i+1})
    movsd   56(%rsp), %xmm0          # f_{i-1}
    movsd   112(%rsp), %xmm1         # f_i
    minsd   %xmm1, %xmm0
    movsd   168(%rsp), %xmm1         # f_{i+1}
    minsd   %xmm1, %xmm0

    movsd   %xmm0, (%r12,%rbx,8)    # flat[i] = result

    # Next iteration
    addq    $1, %rbx
    cmpq    %r14, %rbx
    jl      .Lloop

.Ldone:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size spark_flattening, .-spark_flattening
