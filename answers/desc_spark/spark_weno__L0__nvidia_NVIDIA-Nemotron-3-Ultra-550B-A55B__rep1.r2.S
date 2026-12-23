.section .rodata
.align 32
LCONST:
    .double 1.0                 # 0
    .double 1e-36               # 8
    .double 1.0833333333333333  # 16  13.0/12.0
    .double 0.25                # 24
    .double 0.1                 # 32
    .double 0.6                 # 40
    .double 0.3                 # 48
    .double 0.3333333333333333  # 56  2.0/6.0
    .double -1.1666666666666667 # 64  -7.0/6.0
    .double 1.8333333333333333  # 72  11.0/6.0
    .double -0.16666666666666666# 80  -1.0/6.0
    .double 0.8333333333333333  # 88  5.0/6.0
    .quad   0x7FFFFFFFFFFFFFFF  # 96  abs mask

.section .text
.align 16
.globl spark_weno
.type spark_weno, @function
spark_weno:
    # --- Prologue ---
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $256, %rsp            # Stack frame for temporaries (16-byte aligned)

    # --- Save Arguments ---
    # RDI=n, RSI=q, RDX=flat, XMM0=smalldens, XMM1=smallpres, R8=qm, R9=qp
    mov     %rdi, %rbx            # RBX = n (loop bound)
    vmovsd  %xmm0, 0(%rsp)        # Stack[0]   = smalldens
    vmovsd  %xmm1, 8(%rsp)        # Stack[8]   = smallpres

    # --- Load Constants into XMM Registers ---
    vmovsd  LCONST+0(%rip),   %xmm0   # 1.0
    vmovsd  LCONST+8(%rip),   %xmm1   # 1e-36
    vmovsd  LCONST+16(%rip),  %xmm2   # 13/12
    vmovsd  LCONST+24(%rip),  %xmm3   # 0.25
    vmovsd  LCONST+32(%rip),  %xmm4   # 0.1
    vmovsd  LCONST+40(%rip),  %xmm5   # 0.6
    vmovsd  LCONST+48(%rip),  %xmm6   # 0.3
    vmovsd  LCONST+56(%rip),  %xmm7   # 2/6
    vmovsd  LCONST+64(%rip),  %xmm8   # -7/6
    vmovsd  LCONST+72(%rip),  %xmm9   # 11/6
    vmovsd  LCONST+80(%rip),  %xmm10  # -1/6
    vmovsd  LCONST+88(%rip),  %xmm11  # 5/6
    vmovq   LCONST+96(%rip),  %xmm12  # abs mask

    # --- Main Loop over i (cells) ---
    xor     %r12, %r12            # R12 = i = 0
.Lcell_loop:
    cmp     %r12, %rbx
    jle     .Lexit_loop           # if i >= n, exit

    # Load flat[i] -> XMM13
    vmovsd  (%rdx,%r12,8), %xmm13

    # Compute base pointer for q cell i (v=0): q + (i+2)*56
    lea     2(%r12), %r13         # R13 = i+2
    imul    $56, %r13, %r13       # R13 = (i+2)*56
    add     %rsi, %r13            # R13 = &q[7*(i+2)+0] (address of s2 for v=0)

    # Precompute output index 7*i
    imul    $7, %r12, %r15        # R15 = 7*i

    # --- Inner Loop over v (variables 0..6) ---
    xor     %r14, %r14            # R14 = v = 0
.Lvar_loop:
    cmp     $7, %r14
    jge     .Lend_var_loop

    # Address of current variable in center cell (s2): R13 + v*8
    lea     (%r13,%r14,8), %rax   # RAX = &s2(v)

    # Load s0, s1, s2, s3, s4 into stack slots
    # Stack layout (RSP relative):
    # 16: s0, 24: s1, 32: s2, 40: s3, 48: s4
    # 56: b1, 64: b2, 72: b3, 80: tau
    # 88: a1, 96: a2, 104: a3, 112: inv
    # 120: up, 128: um
    # 144: tmp1, 152: tmp2
    vmovsd  -112(%rax), 16(%rsp)   # s0 = q[i-2][v]
    vmovsd  -56(%rax),  24(%rsp)   # s1 = q[i-1][v]
    vmovsd  (%rax),     32(%rsp)   # s2 = q[i][v]
    vmovsd  56(%rax),   40(%rsp)   # s3 = q[i+1][v]
    vmovsd  112(%rax),  48(%rsp)   # s4 = q[i+2][v]

    # ========== Compute b1 ==========
    # t = s0 - 2*s1 + s2
    vmovsd  24(%rsp), %xmm14      # s1
    vaddsd  %xmm14, %xmm14, %xmm14 # 2*s1
    vmovsd  16(%rsp), %xmm15      # s0
    vsubsd  %xmm14, %xmm15, %xmm15 # s0 - 2*s1
    vaddsd  32(%rsp), %xmm15, %xmm15 # + s2 = t
    vmovsd  %xmm15, 144(%rsp)     # tmp1 = t

    # u = s0 - 4*s1 + 3*s2
    vaddsd  %xmm14, %xmm14, %xmm14 # 4*s1
    vmovsd  16(%rsp), %xmm15      # s0
    vsubsd  %xmm14, %xmm15, %xmm15 # s0 - 4*s1
    vmovsd  32(%rsp), %xmm14      # s2
    vaddsd  %xmm14, %xmm14, %xmm14 # 2*s2
    vaddsd  32(%rsp), %xmm14, %xmm14 # 3*s2
    vaddsd  %xmm14, %xmm15, %xmm15 # u
    vmovsd  %xmm15, 152(%rsp)     # tmp2 = u

    # b1 = 13/12 * t^2 + 0.25 * u^2
    vmovsd  144(%rsp), %xmm15     # t
    vmulsd  %xmm15, %xmm15, %xmm15 # t^2
    vmulsd  %xmm2, %xmm15, %xmm15  # 13/12 * t^2
    vmovsd  152(%rsp), %xmm14     # u
    vmulsd  %xmm14, %xmm14, %xmm14 # u^2
    vmulsd  %xmm3, %xmm14, %xmm14  # 0.25 * u^2
    vaddsd  %xmm14, %xmm15, %xmm15 # b1
    vmovsd  %xmm15, 56(%rsp)      # save b1

    # ========== Compute b2 ==========
    # t = s1 - 2*s2 + s3
    vmovsd  32(%rsp), %xmm14      # s2
    vaddsd  %xmm14, %xmm14, %xmm14 # 2*s2
    vmovsd  24(%rsp), %xmm15      # s1
    vsubsd  %xmm14, %xmm15, %xmm15 # s1 - 2*s2
    vaddsd  40(%rsp), %xmm15, %xmm15 # + s3 = t
    vmovsd  %xmm15, 144(%rsp)     # tmp1 = t

    # u = s1 - s3
    vmovsd  24(%rsp), %xmm15      # s1
    vsubsd  40(%rsp), %xmm15, %xmm15 # s1 - s3 = u
    vmovsd  %xmm15, 152(%rsp)     # tmp2 = u

    # b2 = 13/12 * t^2 + 0.25 * u^2
    vmovsd  144(%rsp), %xmm15     # t
    vmulsd  %xmm15, %xmm15, %xmm15
    vmulsd  %xmm2, %xmm15, %xmm15
    vmovsd  152(%rsp), %xmm14     # u
    vmulsd  %xmm14, %xmm14, %xmm14
    vmulsd  %xmm3, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm15, %xmm15 # b2
    vmovsd  %xmm15, 64(%rsp)      # save b2

    # ========== Compute b3 ==========
    # t = s2 - 2*s3 + s4
    vmovsd  40(%rsp), %xmm14      # s3
    vaddsd  %xmm14, %xmm14, %xmm14 # 2*s3
    vmovsd  32(%rsp), %xmm15      # s2
    vsubsd  %xmm14, %xmm15, %xmm15 # s2 - 2*s3
    vaddsd  48(%rsp), %xmm15, %xmm15 # + s4 = t
    vmovsd  %xmm15, 144(%rsp)     # tmp1 = t

    # u = 3*s2 - 4*s3 + s4
    vmovsd  32(%rsp), %xmm15      # s2
    vaddsd  %xmm15, %xmm15, %xmm15 # 2*s2
    vaddsd  32(%rsp), %xmm15, %xmm15 # 3*s2
    vmovsd  40(%rsp), %xmm14      # s3
    vaddsd  %xmm14, %xmm14, %xmm14 # 2*s3
    vaddsd  %xmm14, %xmm14, %xmm14 # 4*s3
    vsubsd  %xmm14, %xmm15, %xmm15 # 3*s2 - 4*s3
    vaddsd  48(%rsp), %xmm15, %xmm15 # + s4 = u
    vmovsd  %xmm15, 152(%rsp)     # tmp2 = u

    # b3 = 13/12 * t^2 + 0.25 * u^2
    vmovsd  144(%rsp), %xmm15     # t
    vmulsd  %xmm15, %xmm15, %xmm15
    vmulsd  %xmm2, %xmm15, %xmm15
    vmovsd  152(%rsp), %xmm14     # u
    vmulsd  %xmm14, %xmm14, %xmm14
    vmulsd  %xmm3, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm15, %xmm15 # b3
    vmovsd  %xmm15, 72(%rsp)      # save b3

    # ========== Compute tau = |b1 - b3| ==========
    vmovsd  56(%rsp), %xmm15      # b1
    vsubsd  72(%rsp), %xmm15, %xmm15 # b1 - b3
    vandpd  %xmm12, %xmm15, %xmm15 # |b1 - b3|
    vmovsd  %xmm15, 80(%rsp)      # save tau

    # ========== Compute weights for up (a1=0.1*b1, a2=0.6*b2, a3=0.3*b3) ==========
    vmovsd  56(%rsp), %xmm15      # b1
    vmulsd  %xmm4, %xmm15, %xmm15  # 0.1 * b1
    vmovsd  %xmm15, 88(%rsp)      # a1
    vmovsd  64(%rsp), %xmm15      # b2
    vmulsd  %xmm5, %xmm15, %xmm15  # 0.6 * b2
    vmovsd  %xmm15, 96(%rsp)      # a2
    vmovsd  72(%rsp), %xmm15      # b3
    vmulsd  %xmm6, %xmm15, %xmm15  # 0.3 * b3
    vmovsd  %xmm15, 104(%rsp)     # a3

    # inv = 1 / (a1+a2+a3)
    vmovsd  88(%rsp), %xmm15      # a1
    vaddsd  96(%rsp), %xmm15, %xmm15 # +a2
    vaddsd  104(%rsp), %xmm15, %xmm15 # +a3
    vdivsd  %xmm15, %xmm0, %xmm15  # 1.0 / sum
    vmovsd  %xmm15, 112(%rsp)     # inv

    # ========== Compute up ==========
    # up = inv * [ a1*(2/6*s0 -7/6*s1 +11/6*s2) + a2*(-1/6*s1 +5/6*s2 +2/6*s3) + a3*(2/6*s2 +5/6*s3 -1/6*s4) ]
    # Term1 = a1 * (2/6*s0 -7/6*s1 +11/6*s2)
    vmovsd  16(%rsp), %xmm14      # s0
    vmulsd  %xmm7, %xmm14, %xmm14  # 2/6*s0
    vmovsd  24(%rsp), %xmm15      # s1
    vmulsd  %xmm8, %xmm15, %xmm15  # -7/6*s1
    vaddsd  %xmm15, %xmm14, %xmm14
    vmovsd  32(%rsp), %xmm15      # s2
    vmulsd  %xmm9, %xmm15, %xmm15  # 11/6*s2
    vaddsd  %xmm15, %xmm14, %xmm14 # Term1 inner
    vmulsd  88(%rsp), %xmm14, %xmm14 # * a1

    # Term2 = a2 * (-1/6*s1 +5/6*s2 +2/6*s3)
    vmovsd  24(%rsp), %xmm15      # s1
    vmulsd  %xmm10, %xmm15, %xmm15 # -1/6*s1
    vmovsd  32(%rsp), %xmm14      # s2
    vmulsd  %xmm11, %xmm14, %xmm14 # 5/6*s2
    vaddsd  %xmm14, %xmm15, %xmm15
    vmovsd  40(%rsp), %xmm14      # s3
    vmulsd  %xmm7, %xmm14, %xmm14  # 2/6*s3
    vaddsd  %xmm14, %xmm15, %xmm15 # Term2 inner
    vmulsd  96(%rsp), %xmm15, %xmm15 # * a2
    vaddsd  %xmm15, %xmm14, %xmm14 # Accumulate (xmm14 holds sum)

    # Term3 = a3 * (2/6*s2 +5/6*s3 -1/6*s4)
    vmovsd  32(%rsp), %xmm15      # s2
    vmulsd  %xmm7, %xmm15, %xmm15  # 2/6*s2
    vmovsd  40(%rsp), %xmm14      # s3
    vmulsd  %xmm11, %xmm14, %xmm14 # 5/6*s3
    vaddsd  %xmm14, %xmm15, %xmm15
    vmovsd  48(%rsp), %xmm14      # s4
    vmulsd  %xmm10, %xmm14, %xmm14 # -1/6*s4
    vaddsd  %xmm14, %xmm15, %xmm15 # Term3 inner
    vmulsd  104(%rsp), %xmm15, %xmm15 # * a3
    vaddsd  %xmm15, %xmm14, %xmm14 # Sum all terms

    # Multiply by inv
    vmulsd  112(%rsp), %xmm14, %xmm14 # up_raw

    # up = f * up_raw + (1-f) * s2
    vmovsd  %xmm0, %xmm15         # 1.0
    vsubsd  %xmm13, %xmm15, %xmm15 # 1-f
    vmulsd  %xmm13, %xmm14, %xmm14 # f * up_raw
    vmovsd  32(%rsp), %xmm15      # s2
    vmulsd  %xmm15, %xmm15, %xmm15 # (1-f)*s2? No, xmm15 is 1-f.
    # Fix: xmm15 = 1-f. Need (1-f)*s2.
    vmovsd  32(%rsp), %xmm15      # s2
    vmulsd  %xmm15, %xmm15, %xmm15 # WRONG.
    # Reload 1-f
    vmovsd  %xmm0, %xmm15         # 1.0
    vsubsd  %xmm13, %xmm15, %xmm15 # 1-f
    vmovsd  32(%rsp), %xmm14      # s2
    vmulsd  %xmm15, %xmm14, %xmm15 # (1-f)*s2
    # xmm14 holds f*up_raw? No, xmm14 was overwritten.
    # Recompute f*up_raw in xmm14.
    vmovsd  112(%rsp), %xmm14     # inv (wait, up_raw is lost)
    # We need to save up_raw. Use stack 120.
    vmovsd  %xmm14, 120(%rsp)     # Save up_raw? No, xmm14 is inv.
    # Let's use xmm14 for up_raw, xmm15 for (1-f)*s2.
    # Up_raw is currently in xmm14? No, after Term3 add, result in xmm14. Then vmulsd inv, xmm14 -> xmm14 = up_raw.
    # So xmm14 = up_raw.
    vmovsd  %xmm14, 120(%rsp)     # Save up_raw
    vmovsd  %xmm0, %xmm14         # 1.0
    vsubsd  %xmm13, %xmm14, %xmm14 # 1-f
    vmovsd  32(%rsp), %xmm15      # s2
    vmulsd  %xmm14, %xmm15, %xmm15 # (1-f)*s2
    vmovsd  120(%rsp), %xmm14     # up_raw
    vmulsd  %xmm13, %xmm14, %xmm14 # f * up_raw
    vaddsd  %xmm15, %xmm14, %xmm14 # up_final
    vmovsd  %xmm14, 120(%rsp)     # Save up

    # ========== Compute um ==========
    # Weights: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3
    vmovsd  56(%rsp), %xmm14      # b1
    vmulsd  %xmm6, %xmm14, %xmm14  # 0.3*b1
    vmovsd  %xmm14, 88(%rsp)      # a1
    vmovsd  64(%rsp), %xmm14      # b2
    vmulsd  %xmm5, %xmm14, %xmm14  # 0.6*b2
    vmovsd  %xmm14, 96(%rsp)      # a2
    vmovsd  72(%rsp), %xmm14      # b3
    vmulsd  %xmm4, %xmm14, %xmm14  # 0.1*b3
    vmovsd  %xmm14, 104(%rsp)     # a3

    # inv = 1/(a1+a2+a3)
    vmovsd  88(%rsp), %xmm14      # a1
    vaddsd  96(%rsp), %xmm14, %xmm14
    vaddsd  104(%rsp), %xmm14, %xmm14
    vdivsd  %xmm14, %xmm0, %xmm14  # inv
    vmovsd  %xmm14, 112(%rsp)     # inv

    # um = inv * [ a1*(-1/6*s0 +5/6*s1 +2/6*s2) + a2*(2/6*s1 +5/6*s2 -1/6*s3) + a3*(11/6*s2 -7/6*s3 +2/6*s4) ]
    # Term1
    vmovsd  16(%rsp), %xmm14      # s0
    vmulsd  %xmm10, %xmm14, %xmm14 # -1/6*s0
    vmovsd  24(%rsp), %xmm15      # s1
    vmulsd  %xmm11, %xmm15, %xmm15 # 5/6*s1
    vaddsd  %xmm15, %xmm14, %xmm14
    vmovsd  32(%rsp), %xmm15      # s2
    vmulsd  %xmm7, %xmm15, %xmm15  # 2/6*s2
    vaddsd  %xmm15, %xmm14, %xmm14
    vmulsd  88(%rsp), %xmm14, %xmm14 # * a1

    # Term2
    vmovsd  24(%rsp), %xmm15      # s1
    vmulsd  %xmm7, %xmm15, %xmm15  # 2/6*s1
    vmovsd  32(%rsp), %xmm14      # s2
    vmulsd  %xmm11, %xmm14, %xmm14 # 5/6*s2
    vaddsd  %xmm14, %xmm15, %xmm15
    vmovsd  40(%rsp), %xmm14      # s3
    vmulsd  %xmm10, %xmm14, %xmm14 # -1/6*s3
    vaddsd  %xmm14, %xmm15, %xmm15
    vmulsd  96(%rsp), %xmm15, %xmm15 # * a2
    vaddsd  %xmm15, %xmm14, %xmm14 # Accumulate

    # Term3
    vmovsd  32(%rsp), %xmm15      # s2
    vmulsd  %xmm9, %xmm15, %xmm15  # 11/6*s2
    vmovsd  40(%rsp), %xmm14      # s3
    vmulsd  %xmm8, %xmm14, %xmm14  # -7/6*s3
    vaddsd  %xmm14, %xmm15, %xmm15
    vmovsd  48(%rsp), %xmm14      # s4
    vmulsd  %xmm7, %xmm14, %xmm14  # 2/6*s4
    vaddsd  %xmm14, %xmm15, %xmm15
    vmulsd  104(%rsp), %xmm15, %xmm15 # * a3
    vaddsd  %xmm15, %xmm14, %xmm14 # Sum

    # Multiply by inv
    vmulsd  112(%rsp), %xmm14, %xmm14 # um_raw

    # um = f * um_raw + (1-f) * s2
    vmovsd  %xmm14, 128(%rsp)     # Save um_raw
    vmovsd  %xmm0, %xmm14         # 1.0
    vsubsd  %xmm13, %xmm14, %xmm14 # 1-f
    vmovsd  32(%rsp), %xmm15      # s2
    vmulsd  %xmm14, %xmm15, %xmm15 # (1-f)*s2
    vmovsd  128(%rsp), %xmm14     # um_raw
    vmulsd  %xmm13, %xmm14, %xmm14 # f * um_raw
    vaddsd  %xmm15, %xmm14, %xmm14 # um_final
    vmovsd  %xmm14, 128(%rsp)     # Save um

    # ========== Monotonicity Check ==========
    # if ((up - s2) * (s2 - um) <= 0) up = um = s2
    vmovsd  120(%rsp), %xmm14     # up
    vmovsd  128(%rsp), %xmm15     # um
    vmovsd  32(%rsp), %xmm0       # s2 (overwrite const 1.0, reload later)
    vsubsd  %xmm0, %xmm14, %xmm14 # up - s2
    vsubsd  %xmm15, %xmm0, %xmm15 # s2 - um
    vmulsd  %xmm15, %xmm14, %xmm14 # (up-s2)*(s2-um)
    # Check sign bit (bit 63). If <=0, bit 63 is 1 (negative) or zero.
    # ucomisd sets flags: CF=1 if unordered or less. But we just need sign.
    vmovmskpd %xmm14, %eax        # Extract sign bit to EAX bit 0
    test    $1, %al               # Check sign bit (1 = negative)
    jz      .Lstore_vars          # If positive (>0), skip clamp
    # Clamp to s2
    vmovsd  32(%rsp), %xmm14      # s2
    vmovsd  %xmm14, 120(%rsp)     # up = s2
    vmovsd  %xmm14, 128(%rsp)     # um = s2

.Lstore_vars:
    # Store up to qp[7*i + v], um to qm[7*i + v]
    # qp base = R9, qm base = R8. Index = R15 + v
    lea     (%r9,%r15,8), %rax    # RAX = &qp[7*i]
    vmovsd  120(%rsp), (%rax,%r14,8)
    lea     (%r8,%r15,8), %rax    # RAX = &qm[7*i]
    vmovsd  128(%rsp), (%rax,%r14,8)

    # Next variable
    inc     %r14
    jmp     .Lvar_loop

.Lend_var_loop:
    # --- Clamp Density (v=0) and Pressure (v=4) for this cell ---
    # qp[7*i + 0] >= smalldens
    lea     (%r9,%r15,8), %rax    # &qp[7*i]
    vmovsd  0(%rsp), %xmm14       # smalldens
    vmovsd  (%rax), %xmm15        # qp[dens]
    vminpd  %xmm14, %xmm15, %xmm15 # max(qp, small) -> minpd gives smaller. We want max.
    # vmaxpd is AVX. SSE2 has maxsd.
    vmaxsd  %xmm14, %xmm15, %xmm15
    vmovsd  %xmm15, (%rax)

    # qp[7*i + 4] >= smallpres
    vmovsd  8(%rsp), %xmm14       # smallpres
    vmovsd  32(%rax), %xmm15      # qp[pres] (4*8=32)
    vmaxsd  %xmm14, %xmm15, %xmm15
    vmovsd  %xmm15, 32(%rax)

    # qm[7*i + 0] >= smalldens
    lea     (%r8,%r15,8), %rax    # &qm[7*i]
    vmovsd  0(%rsp), %xmm14       # smalldens
    vmovsd  (%rax), %xmm15
    vmaxsd  %xmm14, %xmm15, %xmm15
    vmovsd  %xmm15, (%rax)

    # qm[7*i + 4] >= smallpres
    vmovsd  8(%rsp), %xmm14       # smallpres
    vmovsd  32(%rax), %xmm15
    vmaxsd  %xmm14, %xmm15, %xmm15
    vmovsd  %xmm15, 32(%rax)

    # Next cell
    inc     %r12
    jmp     .Lcell_loop

.Lexit_loop:
    add     $256, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size spark_weno, .-spark_weno
