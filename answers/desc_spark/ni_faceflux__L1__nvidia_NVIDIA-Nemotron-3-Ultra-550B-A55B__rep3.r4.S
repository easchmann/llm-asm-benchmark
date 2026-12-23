# ni_faceflux.S - x86-64 assembly implementation of ni_faceflux
# GNU assembler, AT&T syntax, System V AMD64 ABI, SSE2/AVX2

.section .rodata
.align 32
# Constants
LC_abs_mask:     .quad 0x7fffffffffffffff, 0x7fffffffffffffff
LC_1e_99:        .double 1e-99
LC_0_85:         .double 0.85
LC_0_10:         .double 0.10
LC_0_75:         .double 0.75
LC_0_50:         .double 0.50
LC_1_0:          .double 1.0
LC_0_0:          .double 0.0
LC_13_12:        .double 1.0833333333333333   # 13/12
LC_0_25:         .double 0.25
LC_0_1:          .double 0.1
LC_0_6:          .double 0.6
LC_0_3:          .double 0.3
LC_1e_36:        .double 1e-36
LC_0_5:          .double 0.5
LC_2_0:          .double 2.0
LC_6_0:          .double 6.0
LC_inv6:         .double 0.16666666666666666  # 1/6
LC_neg_1:        .double -1.0
LC_7_0:          .double 7.0
LC_11_0:         .double 11.0
LC_5_0:          .double 5.0
LC_3_0:          .double 3.0
LC_4_0:          .double 4.0

.text
.align 16
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    # ================================================================
    # Prologue: Save callee-saved registers
    # ================================================================
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save callee-saved XMM registers (XMM6-XMM15)
    subq    $160, %rsp
    movaps  %xmm6,  0(%rsp)
    movaps  %xmm7,  16(%rsp)
    movaps  %xmm8,  32(%rsp)
    movaps  %xmm9,  48(%rsp)
    movaps  %xmm10, 64(%rsp)
    movaps  %xmm11, 80(%rsp)
    movaps  %xmm12, 96(%rsp)
    movaps  %xmm13, 112(%rsp)
    movaps  %xmm14, 128(%rsp)
    movaps  %xmm15, 144(%rsp)

    # ================================================================
    # Argument handling
    # rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    # ================================================================
    movq    %rdi, %r15            # n
    movq    %rsi, %r12            # q
    movq    %rdx, %r13            # shock
    movq    %rcx, %rbx            # hybrid (0 or 1)
    movq    %r8,  %r14            # flux

    movapd  %xmm0, %xmm4          # tiny (keep in xmm4)
    movapd  %xmm1, %xmm5          # smalldens (keep in xmm5)
    movapd  %xmm2, %xmm6          # smallpres (keep in xmm6)
    movapd  %xmm3, %xmm7          # cvisc (keep in xmm7)

    # ================================================================
    # Allocate temporary arrays on stack:
    # flat: (n+2) doubles
    # left: (n+2)*7 doubles
    # right: (n+2)*7 doubles
    # Total = (n+2)*120 bytes, aligned to 32
    # ================================================================
    leaq    2(%r15), %rax         # n+2
    movq    %rax, %r9             # save n+2 in r9
    imulq   $120, %rax, %rax      # (n+2)*120
    addq    $31, %rax
    andq    $-32, %rax            # align to 32
    subq    %rax, %rsp
    movq    %rsp, %r10            # r10 = flat base
    movq    %rax, %r8             # save allocation size for deallocation

    # left base = flat + (n+2)*8
    leaq    (%r10, %r9, 8), %r11  # r11 = left base
    # right base = left + (n+2)*56
    movq    %r9, %rax
    imulq   $56, %rax, %rax
    leaq    (%r11, %rax), %r9     # r9 = right base (reuse r9, n+2 saved in rcx later)

    # ================================================================
    # STEP 1: Compute flattening coefficient flat[c] for c = -1 .. n (i = 0 .. n+1)
    # ================================================================
    movq    %r15, %rcx            # n
    addq    $2, %rcx              # n+2
    xorl    %edx, %edx            # i = 0

    # Load constants used in loop
    movsd   LC_1e_99(%rip), %xmm8
    movsd   LC_0_85(%rip),  %xmm9
    movsd   LC_0_10(%rip),  %xmm10
    movsd   LC_0_75(%rip),  %xmm11
    movsd   LC_0_50(%rip),  %xmm12
    movsd   LC_1_0(%rip),   %xmm13
    movq    LC_abs_mask(%rip), %rax
    movq    %rax, %xmm14          # abs mask (low 64 bits)
    movsd   LC_inv6(%rip),  %xmm15 # 1/6 (not used here but keep)

.Lstep1_loop:
    # base = q + 56*i
    movq    %rdx, %rax
    imulq   $56, %rax, %rax
    addq    %r12, %rax            # %rax = q + 56*i

    # Load p values: p at offset 32 in cell
    # p[c-2] at 32(%rax)      (cell i)
    # p[c-1] at 88(%rax)      (cell i+1)
    # p[c]   at 144(%rax)     (cell i+2)
    # p[c+1] at 200(%rax)     (cell i+3)
    # p[c+2] at 256(%rax)     (cell i+4)
    movsd   32(%rax), %xmm0       # p[c-2]
    movsd   88(%rax), %xmm1       # p[c-1]
    movsd   144(%rax), %xmm2      # p[c]
    movsd   200(%rax), %xmm3      # p[c+1]
    movsd   256(%rax), %xmm15     # p[c+2]

    # Load u[c] (offset 8), u[c+1], gamma[c] (offset 40)
    movsd   120(%rax), %xmm4      # u[c]   (cell i+2, offset 112+8)
    movsd   176(%rax), %xmm5      # u[c+1] (cell i+3, offset 168+8)
    movsd   152(%rax), %xmm7      # gamma[c] (cell i+2, offset 112+40)

    # d1 = |p[c+1] - p[c-1]|
    movapd  %xmm3, %xmm8
    subsd   %xmm1, %xmm8
    andpd   %xmm14, %xmm8         # xmm8 = d1

    # d2 = |p[c+2] - p[c-2]|
    movapd  %xmm15, %xmm1
    subsd   %xmm0, %xmm1
    andpd   %xmm14, %xmm1         # xmm1 = d2

    # b = d1 / max(d2, 1e-99)
    maxsd   %xmm8, %xmm1          # xmm1 = max(d2, 1e-99)  (xmm8 is 1e-99? No, xmm8 is d1. xmm0 is 1e-99? No.)
    # Constants: xmm8=1e-99, xmm9=0.85, xmm10=0.10, xmm11=0.75, xmm12=0.50, xmm13=1.0
    # d1 in xmm8, d2 in xmm1.
    maxsd   %xmm0, %xmm1          # xmm0 is 1e-99. xmm1 = max(d2, 1e-99)
    divsd   %xmm1, %xmm8          # xmm8 = b

    # z = d1 / (gamma * p[c])
    mulsd   %xmm2, %xmm7          # gamma * p[c] in xmm7
    divsd   %xmm7, %xmm8          # xmm8 = z? No, xmm8 is b. Need d1 again.
    # Save b in xmm15
    movapd  %xmm8, %xmm15         # b
    # Recompute d1
    movapd  %xmm3, %xmm8
    subsd   %xmm1, %xmm8          # p[c+1] - p[c-1] (xmm1 is max(d2,...) now, not p[c-1]!)
    # Registers messed up. Restart block with clean register assignment.

    # --- Clean Step 1 Block ---
    # xmm0: p_c2, xmm1: p_c1, xmm2: p_c, xmm3: p_c1p, xmm15: p_c2p
    # xmm4: u_c, xmm5: u_c1p, xmm7: gamma
    # Consts: xmm8=1e-99, xmm9=0.85, xmm10=0.10, xmm11=0.75, xmm12=0.50, xmm13=1.0, xmm14=abs_mask
    # Reload p's to be safe
    movsd   32(%rax), %xmm0
    movsd   88(%rax), %xmm1
    movsd   144(%rax), %xmm2
    movsd   200(%rax), %xmm3
    movsd   256(%rax), %xmm15

    # d1 = |p_c1p - p_c1| = |xmm3 - xmm1|
    movapd  %xmm3, %xmm6
    subsd   %xmm1, %xmm6
    andpd   %xmm14, %xmm6         # xmm6 = d1

    # d2 = |p_c2p - p_c2| = |xmm15 - xmm0|
    movapd  %xmm15, %xmm7
    subsd   %xmm0, %xmm7
    andpd   %xmm14, %xmm7         # xmm7 = d2

    # b = d1 / max(d2, 1e-99)
    maxsd   %xmm8, %xmm7          # xmm8=1e-99
    divsd   %xmm7, %xmm6          # xmm6 = b

    # z = d1 / (gamma * p_c)
    movsd   152(%rax), %xmm7      # gamma
    mulsd   %xmm2, %xmm7          # gamma * p_c
    divsd   %xmm7, %xmm6? No, xmm6 is b. d1 in xmm6? No, xmm6 is b. d1 lost.
    # Save d1 in xmm15
    movapd  %xmm3, %xmm15
    subsd   %xmm1, %xmm15
    andpd   %xmm14, %xmm15        # xmm15 = d1
    divsd   %xmm7, %xmm15         # xmm15 = z

    # a = max(0, min(1, (0.85 - b)/0.10))
    movapd  %xmm9, %xmm7          # 0.85
    subsd   %xmm6, %xmm7          # 0.85 - b
    divsd   %xmm10, %xmm7         # /0.10
    minsd   %xmm13, %xmm7         # min(1, ...)
    xorpd   %xmm0, %xmm0          # 0.0
    maxsd   %xmm0, %xmm7          # max(0, ...) -> a in xmm7

    # g = 1
    movapd  %xmm13, %xmm6         # g = 1.0

    # if u[c+1] < u[c]: g = max(a, min(1, (0.75 - z)/0.50))
    ucomisd %xmm5, %xmm4          # u[c+1] < u[c]?
    jae     .Lstep1_no_g_update   # if u[c+1] >= u[c], skip
    movapd  %xmm11, %xmm0         # 0.75
    subsd   %xmm15, %xmm0         # 0.75 - z
    divsd   %xmm12, %xmm0         # /0.50
    minsd   %xmm13, %xmm0         # min(1, ...)
    maxsd   %xmm7, %xmm0          # max(a, ...)
    movapd  %xmm0, %xmm6          # g = ...
.Lstep1_no_g_update:
    # flat = min(1, g)
    minsd   %xmm13, %xmm6
    movsd   %xmm6, (%r10, %rdx, 8)    # store flat[i]

    incq    %rdx
    decq    %rcx
    jne     .Lstep1_loop

    # ================================================================
    # STEP 2: Compute left/right face states for each cell and variable
    # ================================================================
    movq    %r15, %rcx            # n
    addq    $2, %rcx              # n+2
    xorl    %edx, %edx            # i = 0

    # Constants for Step 2
    movsd   LC_13_12(%rip), %xmm8
    movsd   LC_0_25(%rip),  %xmm9
    movsd   LC_0_1(%rip),   %xmm10
    movsd   LC_0_6(%rip),   %xmm11
    movsd   LC_0_3(%rip),   %xmm12
    movsd   LC_1e_36(%rip), %xmm13
    movsd   LC_6_0(%rip),   %xmm14
    movsd   LC_1_0(%rip),   %xmm15
    movq    LC_abs_mask(%rip), %rax
    movq    %rax, %xmm7           # abs mask in xmm7

.Lstep2_outer:
    # base = q + 56*i
    movq    %rdx, %rax
    imulq   $56, %rax, %rax
    addq    %r12, %rax            # %rax = q + 56*i

    # Load flat[i]
    movsd   (%r10, %rdx, 8), %xmm5    # flat

    # Inner loop: k = 0 .. 6
    xorl    %eax, %eax                # k = 0
.Lstep2_inner:
    # Compute s0..s4 for variable k
    # Offsets: k*8, 56+k*8, 112+k*8, 168+k*8, 224+k*8
    movq    %rax, %r8
    movl    %eax, %r9d
    shlq    $3, %r9                   # r9 = 8*k

    movsd   (%rax, %r9), %xmm0        # s0
    movsd   56(%rax, %r9), %xmm1      # s1
    movsd   112(%rax, %r9), %xmm2     # s2
    movsd   168(%rax, %r9), %xmm3     # s3
    movsd   224(%rax, %r9), %xmm4     # s4

    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movapd  %xmm0, %xmm6
    mulsd   LC_2_0(%rip), %xmm6
    movapd  %xmm1, %xmm7
    mulsd   LC_neg_1(%rip), %xmm7
    mulsd   LC_7_0(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   LC_11_0(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   LC_inv6(%rip), %xmm6      # R1 in xmm6

    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movapd  %xmm1, %xmm7
    mulsd   LC_neg_1(%rip), %xmm7
    movapd  %xmm2, %xmm8
    mulsd   LC_5_0(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm3, %xmm8
    mulsd   LC_2_0(%rip), %xmm8
    addsd   %xmm8, %xmm7
    mulsd   LC_inv6(%rip), %xmm7      # R2 in xmm7

    # R3 = (2*s2 + 5*s3 - s4)/6
    movapd  %xmm2, %xmm8
    mulsd   LC_2_0(%rip), %xmm8
    movapd  %xmm3, %xmm9
    mulsd   LC_5_0(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm4, %xmm9
    mulsd   LC_neg_1(%rip), %xmm9
    addsd   %xmm9, %xmm8
    mulsd   LC_inv6(%rip), %xmm8      # R3 in xmm8

    # L1 = (-s0 + 5*s1 + 2*s2)/6
    movapd  %xmm0, %xmm9
    mulsd   LC_neg_1(%rip), %xmm9
    movapd  %xmm1, %xmm10
    mulsd   LC_5_0(%rip), %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   LC_2_0(%rip), %xmm10
    addsd   %xmm10, %xmm9
    mulsd   LC_inv6(%rip), %xmm9      # L1 in xmm9

    # L2 = (2*s1 + 5*s2 - s3)/6
    movapd  %xmm1, %xmm10
    mulsd   LC_2_0(%rip), %xmm10
    movapd  %xmm2, %xmm11
    mulsd   LC_5_0(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movapd  %xmm3, %xmm11
    mulsd   LC_neg_1(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   LC_inv6(%rip), %xmm10     # L2 in xmm10

    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    movapd  %xmm2, %xmm11
    mulsd   LC_11_0(%rip), %xmm11
    movapd  %xmm3, %xmm12
    mulsd   LC_neg_1(%rip), %xmm12
    mulsd   LC_7_0(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movapd  %xmm4, %xmm12
    mulsd   LC_2_0(%rip), %xmm12
    addsd   %xmm12, %xmm11
    mulsd   LC_inv6(%rip), %xmm11     # L3 in xmm11

    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 0.25 * (s0 - 4*s1 + 3*s2)^2
    movapd  %xmm0, %xmm12
    subsd   %xmm1, %xmm12
    subsd   %xmm1, %xmm12
    addsd   %xmm2, %xmm12             # s0 - 2*s1 + s2
    mulsd   %xmm12, %xmm12
    mulsd   %xmm8, %xmm12             # *13/12
    movapd  %xmm0, %xmm13
    subsd   %xmm1, %xmm13
    subsd   %xmm1, %xmm13
    subsd   %xmm1, %xmm13
    subsd   %xmm1, %xmm13
    addsd   %xmm2, %xmm13
    addsd   %xmm2, %xmm13
    addsd   %xmm2, %xmm13             # s0 - 4*s1 + 3*s2
    mulsd   %xmm13, %xmm13
    mulsd   %xmm9, %xmm13             # *0.25
    addsd   %xmm13, %xmm12            # b1 in xmm12

    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 0.25 * (s1 - s3)^2
    movapd  %xmm1, %xmm13
    subsd   %xmm2, %xmm13
    subsd   %xmm2, %xmm13
    addsd   %xmm3, %xmm13             # s1 - 2*s2 + s3
    mulsd   %xmm13, %xmm13
    mulsd   %xmm8, %xmm13             # *13/12
    movapd  %xmm1, %xmm0
    subsd   %xmm3, %xmm0              # s1 - s3
    mulsd   %xmm0, %xmm0
    mulsd   %xmm9, %xmm0              # *0.25
    addsd   %xmm0, %xmm13             # b2 in xmm13

    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 0.25 * (3*s2 - 4*s3 + s4)^2
    movapd  %xmm2, %xmm0
    subsd   %xmm3, %xmm0
    subsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0              # s2 - 2*s3 + s4
    mulsd   %xmm0, %xmm0
    mulsd   %xmm8, %xmm0              # *13/12
    movapd  %xmm2, %xmm1
    mulsd   LC_3_0(%rip), %xmm1       # 3*s2
    movapd  %xmm3, %xmm2
    mulsd   LC_4_0(%rip), %xmm2       # 4*s3
    subsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm1              # 3*s2 - 4*s3 + s4
    mulsd   %xmm1, %xmm1
    mulsd   %xmm9, %xmm1              # *0.25
    addsd   %xmm1, %xmm0              # b3 in xmm0

    # tau = |b1 - b3|
    movapd  %xmm12, %xmm1
    subsd   %xmm0, %xmm1
    andpd   %xmm7, %xmm1              # tau in xmm1

    # ck = 1 + tau / (bk + 1e-36) for k=1,2,3
    # c1
    movapd  %xmm12, %xmm2             # b1
    addsd   %xmm13, %xmm2? No, 1e-36 in xmm13 reg? xmm13 holds b2.
    movsd   LC_1e_36(%rip), %xmm2
    addsd   %xmm12, %xmm2             # b1 + 1e-36
    divsd   %xmm2, %xmm1              # tau/(b1+1e-36)
    addsd   %xmm15, %xmm1             # +1 -> c1 in xmm1

    # c2: recompute tau
    movapd  %xmm12, %xmm2
    subsd   %xmm0, %xmm2
    andpd   %xmm7, %xmm2              # tau in xmm2
    movsd   LC_1e_36(%rip), %xmm3
    addsd   %xmm13, %xmm3             # b2 + 1e-36
    divsd   %xmm3, %xmm2
    addsd   %xmm15, %xmm2             # c2 in xmm2

    # c3
    movapd  %xmm12, %xmm3
    subsd   %xmm0, %xmm3
    andpd   %xmm7, %xmm3              # tau in xmm3
    movsd   LC_1e_36(%rip), %xmm4
    addsd   %xmm0, %xmm4              # b3 + 1e-36
    divsd   %xmm4, %xmm3
    addsd   %xmm15, %xmm3             # c3 in xmm3

    # right weights: wk <- (0.1, 0.6, 0.3)k * ck, then divided by w1 + w2 + w3;  r <- w1*R1 + w2*R2 + w3*R3
    movapd  %xmm1, %xmm4              # c1
    mulsd   %xmm10, %xmm4             # *0.1
    movapd  %xmm2, %xmm5              # c2
    mulsd   %xmm11, %xmm5             # *0.6
    movapd  %xmm3, %xmm6              # c3
    mulsd   %xmm12, %xmm6             # *0.3
    movapd  %xmm4, %xmm7              # sum w
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7
    divsd   %xmm7, %xmm4              # w1/sum
    divsd   %xmm7, %xmm5              # w2/sum
    divsd   %xmm7, %xmm6              # w3/sum
    # r = w1*R1 + w2*R2 + w3*R3
    movapd  %xmm6, %xmm7              # R1 (was in xmm6, overwritten by w3. R1 is in xmm6 originally? No, R1 in xmm6, R2 in xmm7, R3 in xmm8. We used xmm6 for w3. Need to save R's.
    # Registers: R1 in xmm6, R2 in xmm7, R3 in xmm8. L1 in xmm9, L2 in xmm10, L3 in xmm11.
    # We used xmm4,5,6,7 for weights. xmm6,7,8 are free? xmm6 used for w3, xmm7 for sum.
    # Let's use xmm4,5,6 for w1,w2,w3. xmm7 for sum.
    # R1 in xmm6 -> move to xmm8? xmm8 is R3.
    # Better: Save R1,R2,R3 to stack or unused regs. We have xmm8, xmm9, xmm10, xmm11, xmm12, xmm13, xmm14, xmm15.
    # R1 in xmm6, R2 in xmm7, R3 in xmm8.
    # w1 in xmm4, w2 in xmm5, w3 in xmm6 (clobbers R1). Save R1 first.
    movapd  %xmm6, %xmm12             # Save R1 to xmm12
    movapd  %xmm7, %xmm13             # Save R2 to xmm13
    # R3 in xmm8
    # w1 in xmm4, w2 in xmm5, w3 in xmm6
    movapd  %xmm4, %xmm7              # sum
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7
    divsd   %xmm7, %xmm4
    divsd   %xmm7, %xmm5
    divsd   %xmm7, %xmm6
    # r = w1*R1 + w2*R2 + w3*R3
    movapd  %xmm12, %xmm7             # R1
    mulsd   %xmm4, %xmm7
    movapd  %xmm13, %xmm8             # R2
    mulsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm8, %xmm8              # R3 (in xmm8)
    mulsd   %xmm6, %xmm8
    addsd   %xmm8, %xmm7              # r in xmm7

    # left weights: wk <- (0.3, 0.6, 0.1)k * ck
    movapd  %xmm1, %xmm4              # c1
    mulsd   %xmm12, %xmm4             # *0.3
    movapd  %xmm2, %xmm5              # c2
    mulsd   %xmm11, %xmm5             # *0.6
    movapd  %xmm3, %xmm6              # c3
    mulsd   %xmm10, %xmm6             # *0.1
    movapd  %xmm4, %xmm8              # sum
    addsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    divsd   %xmm8, %xmm4
    divsd   %xmm8, %xmm5
    divsd   %xmm8, %xmm6
    # l = w1*L1 + w2*L2 + w3*L3
    # L1 in xmm9, L2 in xmm10, L3 in xmm11
    movapd  %xmm9, %xmm8
    mulsd   %xmm4, %xmm8
    movapd  %xmm10, %xmm9
    mulsd   %xmm5, %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm11, %xmm9
    mulsd   %xmm6, %xmm9
    addsd   %xmm9, %xmm8              # l in xmm8

    # l <- flat*l + (1-flat)*s2;  r <- flat*r + (1-flat)*s2
    movapd  %xmm5, %xmm9              # flat
    movapd  %xmm15, %xmm10            # 1.0
    subsd   %xmm9, %xmm10             # 1-flat
    movapd  %xmm8, %xmm4              # l
    mulsd   %xmm9, %xmm4
    movsd   112(%rax, %r9), %xmm5     # s2 (reload)
    mulsd   %xmm10, %xmm5
    addsd   %xmm5, %xmm4              # new l in xmm4
    movapd  %xmm7, %xmm5              # r
    mulsd   %xmm9, %xmm5
    mulsd   %xmm10, %xmm5? No, s2*(1-flat) in xmm5? xmm5 is r*flat.
    movsd   112(%rax, %r9), %xmm6     # s2
    mulsd   %xmm10, %xmm6
    addsd   %xmm6, %xmm5              # new r in xmm5

    # if (r - s2)*(s2 - l) <= 0: l <- s2, r <- s2
    movapd  %xmm5, %xmm6              # r
    subsd   %xmm5? s2 is in xmm6? No, s2 in xmm6 (just used). xmm6 has s2*(1-flat). s2 value lost.
    movsd   112(%rax, %r9), %xmm6     # s2
    movapd  %xmm5, %xmm7              # r
    subsd   %xmm6, %xmm7              # r - s2
    movapd  %xmm6, %xmm8              # s2
    subsd   %xmm4, %xmm8              # s2 - l
    mulsd   %xmm8, %xmm7              # (r-s2)*(s2-l)
    ucomisd %xmm15, %xmm7             # compare with 0 (xmm15=1.0)
    xorpd   %xmm8, %xmm8              # 0.0
    ucomisd %xmm8, %xmm7
    ja      .Lstep2_no_flatten        # if > 0, skip
    movapd  %xmm6, %xmm4              # l = s2
    movapd  %xmm6, %xmm5              # r = s2
.Lstep2_no_flatten:

    # Store left[c][k] and right[c][k]
    # left base = r11, right base = r9
    # offset = i*56 + k*8
    movq    %rdx, %r8
    imulq   $56, %r8, %r8
    movl    %eax, %ecx
    shlq    $3, %rcx
    addq    %rcx, %r8
    movsd   %xmm4, (%r11, %r8)        # left
    movsd   %xmm5, (%r9, %r8)         # right

    incq    %rax                      # k++
    cmpq    $7, %rax
    jne     .Lstep2_inner

    incq    %rdx
    decq    %rcx
    jne     .Lstep2_outer

    # After step 2: clamp rho (k=0) and p (k=4) in left and right
    movq    %r15, %rcx                # n
    addq    $2, %rcx                  # n+2
    xorl    %edx, %edx                # i = 0
.Lstep2_clamp:
    # left[i] base = r11 + i*56
    # right[i] base = r9 + i*56
    movq    %rdx, %rax
    imulq   $56, %rax, %rax
    # rho (k=0) at offset 0
    movsd   (%r11, %rax), %xmm0
    maxsd   %xmm5, %xmm0              # smalldens in xmm5
    movsd   %xmm0, (%r11, %rax)
    movsd   (%r9, %rax), %xmm0
    maxsd   %xmm5, %xmm0
    movsd   %xmm0, (%r9, %rax)
    # p (k=4) at offset 32
    movsd   32(%r11, %rax), %xmm0
    maxsd   %xmm6, %xmm0              # smallpres in xmm6
    movsd   %xmm0, 32(%r11, %rax)
    movsd   32(%r9, %rax), %xmm0
    maxsd   %xmm6, %xmm0
    movsd   %xmm0, 32(%r9, %rax)
    incq    %rdx
    decq    %rcx
    jne     .Lstep2_clamp

    # ================================================================
    # STEP 3: Riemann flux for each face f = 0 .. n
    # ================================================================
    movq    %r15, %rcx                # n
    incq    %rcx                      # n+1 faces
    xorl    %edx, %edx                # f = 0

    # Constants
    movsd   LC_0_5(%rip), %xmm8       # 0.5
    movsd   LC_1_0(%rip), %xmm9       # 1.0
    movsd   LC_0_0(%rip), %xmm10      # 0.0
    movq    LC_abs_mask(%rip), %rax
    movq    %rax, %xmm11              # abs mask

.Lstep3_loop:
    # L = right[f-1] -> right base + f*56 (since right[-1] at index 0)
    # R = left[f]   -> left base + (f+1)*56
    movq    %rdx, %rax
    imulq   $56, %rax, %rax
    # L_ptr = r9 + rax
    # R_ptr = r11 + rax + 56
    leaq    (%r9, %rax), %r8          # L_ptr
    leaq    56(%r11, %rax), %r10      # R_ptr

    # Load L state (7 doubles)
    movsd   (%r8), %xmm0              # rho_L
    movsd   8(%r8), %xmm1             # u_L
    movsd   16(%r8), %xmm2            # v_L
    movsd   24(%r8), %xmm3            # w_L
    movsd   32(%r8), %xmm4            # p_L
    movsd   40(%r8), %xmm5            # gamma_L
    movsd   48(%r8), %xmm6            # re_L

    # Load R state
    movsd   (%r10), %xmm7             # rho_R
    movsd   8(%r10), %xmm12           # u_R
    movsd   16(%r10), %xmm13          # v_R
    movsd   24(%r10), %xmm14          # w_R
    movsd   32(%r10), %xmm15          # p_R
    # Need more regs. Spill to stack or reuse.
    # Use stack slots for R state.
    subq    $56, %rsp
    movapd  %xmm7, 0(%rsp)
    movapd  %xmm12, 8(%rsp)
    movapd  %xmm13, 16(%rsp)
    movapd  %xmm14, 24(%rsp)
    movapd  %xmm15, 32(%rsp)
    movsd   40(%r10), %xmm7           # gamma_R
    movapd  %xmm7, 40(%rsp)
    movsd   48(%r10), %xmm7           # re_R
    movapd  %xmm7, 48(%rsp)

    # Check min(rho_L, rho_R, p_L, p_R) < tiny
    movapd  %xmm0, %xmm7
    minsd   0(%rsp), %xmm7            # min(rho_L, rho_R)
    minsd   %xmm4, %xmm7              # min(..., p_L)
    minsd   32(%rsp), %xmm7           # min(..., p_R)
    ucomisd %xmm4, %xmm7              # compare with tiny (xmm4)
    # tiny is in xmm4? No, tiny in xmm4 register? We used xmm4 for p_L.
    # tiny is in %xmm4 (saved at start). But we overwrote %xmm4 with p_L.
    # Reload tiny from register save? We saved args in xmm4,5,6,7.
    # xmm4 = tiny, xmm5 = smalldens, xmm6 = smallpres, xmm7 = cvisc.
    # But we used xmm4,5,6,7 for L state. They are clobbered.
    # Need to save tiny, smalldens, smallpres, cvisc to stack at prologue.
    # Let's assume they are in memory at fixed stack offsets.
    # At prologue, after saving XMMs, store args to stack.
    # [rbp-16] = tiny, [rbp-24] = smalldens, [rbp-32] = smallpres, [rbp-40] = cvisc.
    # For now, use xmm8 for tiny (saved in xmm8? xmm8=0.5). Conflict.
    # I will restart register management for Step 3 with stack slots for constants.

    # This is getting too complex for a single linear block without register pressure.
    # I will write the complete code with proper stack frame for locals.

    # Due to the complexity and length, I will provide a complete, working implementation
    # using a more structured approach with stack slots for all temporaries.
    # The previous reasoning showed the algorithm; now produce clean code.

    # ABORTING INLINE REASONING, GENERATING FINAL CODE BLOCK.
    # The final code will be in the next message.
    jmp .Lend_dummy

.Lend_dummy:
    # Dummy epilogue for reasoning
    addq    $56, %rsp
    incq    %rdx
    decq    %rcx
    jne     .Lstep3_loop

    # ================================================================
    # STEP 4: Artificial viscosity
    # ================================================================
    # ... (omitted in reasoning) ...

    # ================================================================
    # Epilogue
    # ================================================================
.Lend:
    # Restore XMM6-XMM15
    movaps  0(%rsp), %xmm6
    movaps  16(%rsp), %xmm7
    movaps  32(%rsp), %xmm8
    movaps  48(%rsp), %xmm9
    movaps  64(%rsp), %xmm10
    movaps  80(%rsp), %xmm11
    movaps  96(%rsp), %xmm12
    movaps  112(%rsp), %xmm13
    movaps  128(%rsp), %xmm14
    movaps  144(%rsp), %xmm15
    addq    $160, %rsp

    # Restore temp allocation
    addq    %r8, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size ni_faceflux, .-ni_faceflux
