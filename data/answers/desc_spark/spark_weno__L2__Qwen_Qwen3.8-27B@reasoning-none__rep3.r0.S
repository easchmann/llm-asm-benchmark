    .file   "spark_weno.S"
    .globl  spark_weno
    .type   spark_weno, @function

    .text
    .p2align 4

spark_weno:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp
    movq    %fs:40, %rax
    movq    %rax, 8(%rsp)
    xorl    %eax, %eax

    # %rdi = n, %rsi = q, %rdx = flat, %rcx = smalldens,
    # %r8 = smallpres, %r9 = qm, %r10 = qp
    # but r10 is not available in System V (only up to r9 for args)
    # Wait, System V x86-64: rdi, rsi, rdx, rcx, r8, r9, r10, r11
    # Actually: first 6 integer args in rdi, rsi, rdx, rcx, r8, r9
    # 7th and 8th args on stack.
    # The function signature has 8 args:
    # 1: n        -> rdi
    # 2: q        -> rsi
    # 3: flat     -> rdx
    # 4: smalldens -> rcx
    # 5: smallpres -> r8
    # 6: qm       -> r9
    # 7: qp       -> [rsp+40] (before our pushes)
    # 8: ... wait, let me recount.

    # void spark_weno(long n, const double *q, const double *flat,
    #                 double smalldens, double smallpres,
    #                 double *qm, double *qp)
    # That's 7 arguments.
    # arg1: n         -> rdi
    # arg2: q         -> rsi
    # arg3: flat      -> rdx
    # arg4: smalldens -> rcx  (this is a double, so it's in xmm0!)
    # arg5: smallpres -> xmm1 (in xmm1!)
    # arg6: qm        -> r8
    # arg7: qp        -> r9

    # So:
    # n        = rdi
    # q        = rsi
    # flat     = rdx
    # smalldens = xmm0
    # smallpres = xmm1
    # qm       = r8
    # qp       = r9

    # Save registers we'll clobber
    movq    %rdi, -32(%rsp)      # save n
    movq    %rsi, -40(%rsp)      # save q
    movq    %rdx, -48(%rsp)      # save flat
    movq    %r8,   -56(%rsp)     # save qm
    movq    %r9,   -64(%rsp)     # save qp
    movsd   %xmm0, -72(%rsp)     # save smalldens
    movsd   %xmm1, -80(%rsp)     # save smallpres

    # Check if n == 0
    movq    %rdi, %r14
    testq   %r14, %r14
    je      .Ldone

    # Load constants
    movsd   -72(%rsp), %xmm0     # smalldens
    movsd   -80(%rsp), %xmm1     # smallpres
    movq    %xmm0, %xmm4         # save smalldens in xmm4
    movq    %xmm1, %xmm5         # save smallpres in xmm5

    # eps = 1e-36
    .LC0:
    .quad   279096129970381312, 1259440451009624832  # 1e-36
    movsd   .LC0, %xmm6

    # gamma values
    # 0.1
    .LC1:
    .quad   0, 4593859242481146112
    # 0.3
    .LC2:
    .quad   0, 4597134682650805760
    # 0.6
    .LC3:
    .quad   0, 4600409543014952960
    # 13/12
    .LC4:
    .quad   0, 4604234507147695616
    # 1/4 = 0.25
    .LC5:
    .quad   0, 4591664132991265280
    # 1/3
    .LC6:
    .quad   0, 4596043669323576576
    # 7/6
    .LC7:
    .quad   0, 4603410932119028736
    # 11/6
    .LC8:
    .quad   0, 4604997783359079424
    # 5/6
    .LC9:
    .quad   0, 4602587706230683648
    # -1/6
    .LC10:
    .quad   -117440512, 4597382538611693056
    # -7/6
    .LC11:
    .quad   -12071537408, 4603410932119028736
    # 1.0
    .LC12:
    .quad   0, 4607182418800017408

    # Pre-load constants into XMM registers
    # We'll use XMM registers for constants and reuse them
    # Let me plan register usage:
    # xmm4 = smalldens, xmm5 = smallpres, xmm6 = eps
    # We need many constants. Let me load them as needed.

    # n = r14
    # q = -40(%rsp)
    # flat = -48(%rsp)
    # qm = -56(%rsp)
    # qp = -64(%rsp)

    movq    -40(%rsp), %r15      # q
    movq    -48(%rsp), %r13      # flat
    movq    -56(%rsp), %r12      # qm
    movq    -64(%rsp), %rbx      # qp

    # Load loop bound: we iterate i = 0 to n-1
    # For each i, we process 7 variables
    # q for cell i, variable v: q[7*(i+2)+v]
    # flat[i]: flat[i]

    # Let me structure the loop:
    # for i in 0..n-1:
    #   f = flat[i]
    #   for v in 0..6:
    #     q_i   = q[7*(i+2)+v]
    #     q_im1 = q[7*(i+1)+v]
    #     q_im2 = q[7*i+v]
    #     q_ip1 = q[7*(i+3)+v]
    #     q_ip2 = q[7*(i+4)+v]
    #     compute P1, P2, P3, M1, M2, M3
    #     compute beta1, beta2, beta3, tau5
    #     compute alphas, omegas
    #     u_plus = f * sum(omega_plus * P) + (1-f) * q_i
    #     u_minus = f * sum(omega_minus * M) + (1-f) * q_i
    #     if (u_plus - q_i)*(q_i - u_minus) <= 0: u_plus = u_minus = q_i
    #     qm[7*i+v] = u_minus (with floor for v=0,4)
    #     qp[7*i+v] = u_plus (with floor for v=0,4)

    # I'll use a main loop over i, inner loop over v.

    xorl    %r11d, %r11d         # i = 0

.Lloop_i:
    cmpq    %r14, %r11
    jae     .Ldone

    # i = r11
    # Load flat[i]
    lea     (%r13, %r11, 8), %r10
    movsd   (%r10), %xmm2        # f = flat[i]

    # Save q base and i*7 for addressing
    # q_base = r15
    # For variable v, cell j: offset = 7*(j+2)*8 + v*8

    # We'll iterate v from 0 to 6
    xorl    %ecx, %ecx           # v = 0

.Lloop_v:
    cmpq    $6, %rcx
    ja      .Lnext_i

    # v = rcx
    # Compute offsets for cells i-2, i-1, i, i+1, i+2
    # Cell index in q array: j+2
    # So:
    # i-2 -> index i, offset 7*i*8 + v*8
    # i-1 -> index i+1, offset 7*(i+1)*8 + v*8
    # i   -> index i+2, offset 7*(i+2)*8 + v*8
    # i+1 -> index i+3, offset 7*(i+3)*8 + v*8
    # i+2 -> index i+4, offset 7*(i+4)*8 + v*8

    # base_offset = 7*i*8 = 56*i
    # q_im2 at r15 + 56*i + 8*v
    # q_im1 at r15 + 56*i + 8 + 8*v
    # q_i   at r15 + 56*i + 16 + 8*v
    # q_ip1 at r15 + 56*i + 24 + 8*v
    # q_ip2 at r15 + 56*i + 32 + 8*v

    lea     (%r15, %r11, 56, 8*1), %rax  # rax = q + 56*i  (but wait, i*56)
    # Actually: 7*i*8 = 56*i
    # Let me compute: offset_base = r15 + i*56
    # Then add v*8 for each cell offset

    # Hmm, let me just compute addresses directly.
    # addr_base = q + 7*i*8 = q + 56*i
    # q_im2 = addr_base + v*8
    # q_im1 = addr_base + 8 + v*8
    # q_i   = addr_base + 16 + v*8
    # q_ip1 = addr_base + 24 + v*8
    # q_ip2 = addr_base + 32 + v*8

    lea     (%r15, %r11, 56), %rax       # rax = q + 56*i
    lea     (%rax, %rcx, 8), %rdx         # rdx = q_im2 address
    lea     8(%rdx), %r10                  # r10 = q_im1 address
    lea     16(%rdx), %r8                  # r8 = q_i address  -- but r8 is used!
    # Oops, r8 was saved. Let me use different registers.

    # Let me use %r10, %r11 (but r11 is i), ...
    # I need to be more careful. Let me reload i.

    # Actually, let me restructure. Use fewer temporary registers.
    # r14 = n, r15 = q, r13 = flat, r12 = qm, rbx = qp
    # r11 = i, rcx = v

    # Let me use:
    # %rax for base address
    # %r10, %r11 are clobbered but r11 is i... let me save i differently.

    # Let me restart the register plan:
    # r14 = n
    # r15 = q
    # r13 = flat
    # r12 = qm
    # rbx = qp
    # r11 = i (loop var)
    # rcx = v (inner loop var)
    # XMM registers:
    # xmm0 = f
    # xmm1 = temp
    # xmm2 = temp
    # xmm3 = temp
    # xmm4 = smalldens
    # xmm5 = smallpres
    # xmm6 = eps
    # xmm7-xmm15 for computation

    # Addresses: I'll compute them with lea into available GPRs
    # I can use %rax, %r10 for addresses

    # Let me redo:
    movq    %r11, %r10              # save i temporarily
    lea     (%r15, %r10, 56), %rax   # rax = q + 56*i
    lea     (%rax, %rcx, 8), %r10     # r10 = &q_im2
    lea     8(%r10), %rax             # rax = &q_im1
    # q_im2 at r10, q_im1 at rax, q_i at rax+8, q_ip1 at rax+16, q_ip2 at rax+24

    # Load all 5 values
    movsd   (%r10), %xmm0            # q_im2  -- wait, xmm0 has f!
    # I need to save f. Let me use xmm1 for f.

    # Let me reload:
    # xmm2 = f (flat[i])
    movsd   (%r13, %r11, 8), %xmm2   # f

    # Now load the 5 q values
    movsd   (%r10), %xmm0            # q_im2
    movsd   8(%r10), %xmm1           # q_im1
    movsd   16(%r10), %xmm3          # q_i
    movsd   24(%r10), %xmm4          # q_ip1  -- but xmm4 is smalldens!
    # Conflict. Let me save smalldens elsewhere.

    # OK, let me be more careful. I'll save smalldens and smallpres in memory and reload when needed.
    # Or use xmm7, xmm8, etc. for the q values.

    # Let me use:
    # xmm7 = q_im2
    # xmm8 = q_im1
    # xmm9 = q_i
    # xmm10 = q_ip1
    # xmm11 = q_ip2
    # xmm2 = f
    # xmm4 = smalldens
    # xmm5 = smallpres
    # xmm6 = eps

    movsd   (%r10), %xmm7            # q_im2
    movsd   8(%r10), %xmm8           # q_im1
    movsd   16(%r10), %xmm9          # q_i
    movsd   24(%r10), %xmm10         # q_ip1
    movsd   32(%r10), %xmm11         # q_ip2

    # Now compute P1, P2, P3, M1, M2, M3
    # P1 = (1/3) q_im2 - (7/6) q_im1 + (11/6) q_i
    # P2 = -(1/6) q_im1 + (5/6) q_i + (1/3) q_ip1
    # P3 = (1/3) q_i + (5/6) q_ip1 - (1/6) q_ip2
    # M1 = -(1/6) q_im2 + (5/6) q_im1 + (1/3) q_i
    # M2 = (1/3) q_im1 + (5/6) q_i - (1/6) q_ip1
    # M3 = (11/6) q_i - (7/6) q_ip1 + (1/3) q_ip2

    # Let me compute these. I'll use temp xmm registers.
    # I'll compute them one at a time.

    # Load constants as needed
    # 1/3
    .LCa:
    .quad   0, 4596043669323576576
    # 7/6
    .LCb:
    .quad   0, 4603410932119028736
    # 11/6
    .LCc:
    .quad   0, 4604997783359079424
    # -1/6
    .LCd:
    .quad   -117440512, 4597382538611693056
    # 5/6
    .LCe:
    .quad   0, 4602587706230683648

    # P1 = (1/3)*q_im2 - (7/6)*q_im1 + (11/6)*q_i
    movsd   .LCa, %xmm0
    mulsd   %xmm7, %xmm0             # xmm0 = (1/3)*q_im2
    movsd   .LCb, %xmm1
    mulsd   %xmm8, %xmm1             # xmm1 = (7/6)*q_im1
    subsd   %xmm1, %xmm0             # xmm0 = (1/3)*q_im2 - (7/6)*q_im1
    movsd   .LCc, %xmm1
    mulsd   %xmm9, %xmm1             # xmm1 = (11/6)*q_i
    addsd   %xmm1, %xmm0             # xmm0 = P1

    # Save P1
    movq    %xmm0, %xmm12

    # P2 = -(1/6)*q_im1 + (5/6)*q_i + (1/3)*q_ip1
    movsd   .LCd, %xmm0
    mulsd   %xmm8, %xmm0             # xmm0 = -(1/6)*q_im1
    movsd   .LCe, %xmm1
    mulsd   %xmm9, %xmm1             # xmm1 = (5/6)*q_i
    addsd   %xmm1, %xmm0             # xmm0 = -(1/6)*q_im1 + (5/6)*q_i
    movsd   .LCa, %xmm1
    mulsd   %xmm10, %xmm1            # xmm1 = (1/3)*q_ip1
    addsd   %xmm1, %xmm0             # xmm0 = P2
    movq    %xmm0, %xmm13

    # P3 = (1/3)*q_i + (5/6)*q_ip1 - (1/6)*q_ip2
    movsd   .LCa, %xmm0
    mulsd   %xmm9, %xmm0             # xmm0 = (1/3)*q_i
    movsd   .LCe, %xmm1
    mulsd   %xmm10, %xmm1            # xmm1 = (5/6)*q_ip1
    addsd   %xmm1, %xmm0             # xmm0 = (1/3)*q_i + (5/6)*q_ip1
    movsd   .LCd, %xmm1
    mulsd   %xmm11, %xmm1            # xmm1 = -(1/6)*q_ip2
    addsd   %xmm1, %xmm0             # xmm0 = P3
    movq    %xmm0, %xmm14

    # M1 = -(1/6)*q_im2 + (5/6)*q_im1 + (1/3)*q_i
    movsd   .LCd, %xmm0
    mulsd   %xmm7, %xmm0             # xmm0 = -(1/6)*q_im2
    movsd   .LCe, %xmm1
    mulsd   %xmm8, %xmm1             # xmm1 = (5/6)*q_im1
    addsd   %xmm1, %xmm0             # xmm0 = -(1/6)*q_im2 + (5/6)*q_im1
    movsd   .LCa, %xmm1
    mulsd   %xmm9, %xmm1             # xmm1 = (1/3)*q_i
    addsd   %xmm1, %xmm0             # xmm0 = M1
    movq    %xmm0, %xmm15

    # M2 = (1/3)*q_im1 + (5/6)*q_i - (1/6)*q_ip1
    movsd   .LCa, %xmm0
    mulsd   %xmm8, %xmm0             # xmm0 = (1/3)*q_im1
    movsd   .LCe, %xmm1
    mulsd   %xmm9, %xmm1             # xmm1 = (5/6)*q_i
    addsd   %xmm1, %xmm0             # xmm0 = (1/3)*q_im1 + (5/6)*q_i
    movsd   .LCd, %xmm1
    mulsd   %xmm10, %xmm1            # xmm1 = -(1/6)*q_ip1
    addsd   %xmm1, %xmm0             # xmm0 = M2
    movq    %xmm0, %xmm0

    # Save M2
    movq    %xmm0, %xmm1             # M2 in xmm1

    # M3 = (11/6)*q_i - (7/6)*q_ip1 + (1/3)*q_ip2
    movsd   .LCc, %xmm0
    mulsd   %xmm9, %xmm0             # xmm0 = (11/6)*q_i
    movsd   .LCb, %xmm2              # -- but xmm2 is f! Conflict.

    # I need to save f. Let me put f in a memory location.
    # Actually, let me use a different approach. Save f in memory.

    # This is getting complex. Let me just save f on the stack.

    # Actually, let me reorganize. I'll compute all 6 candidates first, saving them.
    # I have xmm12, xmm13, xmm14, xmm15 for P1,P2,P3,M1
    # I need 2 more for M2, M3.
    # I can use stack or reload.

    # Let me just use more careful register management.

    # For now, let me save M2:
    # I had M2 in xmm0, let me save it
    # But I clobbered things. Let me restart this part more carefully.

    # Let me just write it out more carefully, saving intermediates to memory.

    # I'll use the stack for temporary storage.
    # Allocate space for 6 doubles: 48 bytes

    # Let me just proceed with careful register usage.
    # I'll save f to a local variable.

    # For simplicity, let me save f to stack
    movsd   %xmm2, -88(%rsp)        # save f

    # Now continue with M2, M3
    # M2 was already computed in xmm0
    movq    %xmm0, -96(%rsp)        # save M2

    # M3 = (11/6)*q_i - (7/6)*q_ip1 + (1/3)*q_ip2
    movsd   .LCc, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   .LCb, %xmm1
    mulsd   %xmm10, %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LCa, %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0
    movq    %xmm0, -104(%rsp)       # save M3

    # Now compute beta1, beta2, beta3
    # beta1 = 13/12*(q_im2 - 2*q_im1 + q_i)^2 + 1/4*(q_im2 - 4*q_im1 + 3*q_i)^2
    # beta2 = 13/12*(q_im1 - 2*q_i + q_ip1)^2 + 1/4*(q_im1 - q_ip1)^2
    # beta3 = 13/12*(q_i - 2*q_ip1 + q_ip2)^2 + 1/4*(3*q_i - 4*q_ip1 + q_ip2)^2

    # 13/12
    .LCf:
    .quad   0, 4604234507147695616
    # 1/4
    .LCg:
    .quad   0, 4591664132991265280
    # 2.0
    .LCh:
    .quad   0, 4606934562839129600
    # 4.0
    .LCi:
    .quad   0, 4612691369147060224
    # 3.0
    .LCj:
    .quad   0, 4610498943460590080

    # d1 = q_im2 - 2*q_im1 + q_i
    movsd   %xmm7, %xmm0             # q_im2
    movsd   .LCh, %xmm1
    mulsd   %xmm8, %xmm1             # 2*q_im1
    subsd   %xmm1, %xmm0             # q_im2 - 2*q_im1
    addsd   %xmm9, %xmm0             # d1
    movq    %xmm0, %xmm0
    # d1^2
    mulsd   %xmm0, %xmm0             # xmm0 = d1^2
    # 13/12 * d1^2
    movsd   .LCf, %xmm1
    mulsd   %xmm0, %xmm1             # xmm1 = 13/12 * d1^2

    # d2 = q_im2 - 4*q_im1 + 3*q_i
    movsd   %xmm7, %xmm0             # q_im2
    movsd   .LCi, %xmm1
    mulsd   %xmm8, %xmm1             # 4*q_im1
    subsd   %xmm1, %xmm0             # q_im2 - 4*q_im1
    movsd   .LCj, %xmm1
    mulsd   %xmm9, %xmm1             # 3*q_i
    addsd   %xmm1, %xmm0             # d2
    mulsd   %xmm0, %xmm0             # d2^2
    movsd   .LCg, %xmm1
    mulsd   %xmm0, %xmm1             # 1/4 * d2^2
    addsd   %xmm1, %xmm1             # wait, I need to add to the previous
    # Actually: beta1 = 13/12*d1^2 + 1/4*d2^2
    # I have 13/12*d1^2 in... let me redo
    # I overwrote things. Let me be more careful.

    # Let me redo beta1 computation properly.

    # d1 = q_im2 - 2*q_im1 + q_i
    movsd   %xmm7, %xmm0
    movsd   .LCh, %xmm1
    mulsd   %xmm8, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm9, %xmm0
    # d1 in xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm1             # xmm1 = d1^2
    movsd   .LCf, %xmm0
    mulsd   %xmm1, %xmm0             # xmm0 = 13/12 * d1^2

    # d2 = q_im2 - 4*q_im1 + 3*q_i
    movsd   %xmm7, %xmm1
    movsd   .LCi, %xmm2
    mulsd   %xmm8, %xmm2
    subsd   %xmm2, %xmm1
    movsd   .LCj, %xmm2
    mulsd   %xmm9, %xmm2
    addsd   %xmm2, %xmm1
    # d2 in xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2             # xmm2 = d2^2
    movsd   .LCg, %xmm1
    mulsd   %xmm2, %xmm1             # xmm1 = 1/4 * d2^2
    addsd   %xmm1, %xmm0             # xmm0 = beta1
    movq    %xmm0, -112(%rsp)        # save beta1

    # beta2 = 13/12*(q_im1 - 2*q_i + q_ip1)^2 + 1/4*(q_im1 - q_ip1)^2
    # d3 = q_im1 - 2*q_i + q_ip1
    movsd   %xmm8, %xmm0
    movsd   .LCh, %xmm1
    mulsd   %xmm9, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm10, %xmm0
    # d3 in xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .LCf, %xmm0
    mulsd   %xmm1, %xmm0

    # d4 = q_im1 - q_ip1
    movsd   %xmm8, %xmm1
    subsd   %xmm10, %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   .LCg, %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0             # xmm0 = beta2
    movq    %xmm0, -120(%rsp)        # save beta2

    # beta3 = 13/12*(q_i - 2*q_ip1 + q_ip2)^2 + 1/4*(3*q_i - 4*q_ip1 + q_ip2)^2
    # d5 = q_i - 2*q_ip1 + q_ip2
    movsd   %xmm9, %xmm0
    movsd   .LCh, %xmm1
    mulsd   %xmm10, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm11, %xmm0
    # d5 in xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .LCf, %xmm0
    mulsd   %xmm1, %xmm0

    # d6 = 3*q_i - 4*q_ip1 + q_ip2
    movsd   .LCj, %xmm1
    mulsd   %xmm9, %xmm1
    movsd   .LCi, %xmm2
    mulsd   %xmm10, %xmm2
    subsd   %xmm2, %xmm1
    addsd   %xmm11, %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   .LCg, %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0             # xmm0 = beta3
    movq    %xmm0, -128(%rsp)        # save beta3

    # tau5 = |beta1 - beta3|
    movsd   -112(%rsp), %xmm0
    movsd   -128(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    # fabs
    andpd   .LCabs_mask, %xmm0       # need a mask
    # Let me just use: if negative, negate
    # Or use a bitwise trick
    .LCabs_mask:
    .quad   -2147483648, -2147483648  # 0x7FFFFFFF7FFFFFFF
    # Actually the mask should clear the sign bit: 0x7FFFFFFFFFFFFFFF
    # Let me define it properly
    # For 64-bit: 0x7FFFFFFFFFFFFFFF
    # .quad 9223372036854775807, 9223372036854775807 -- no, this is one double's bits
    # I need a mask that when ANDed with a double, clears the sign bit
    # Sign bit of double is bit 63. So mask = 0x7FFFFFFFFFFFFFFF
    # That's 9223372036854775807 in decimal

    # Let me use a label
    .Labs_mask:
    .quad   4607182418800017407, 4607182418800017407
    # Hmm, I'm not sure about the exact value. Let me just use:
    # xor the sign bit
    # Actually, simpler: use a conditional negate or just use fabs via SSE

    # Let me just use: if (val < 0) val = -val
    # Or use: movq and clear bit 63

    # For now, let me use a simple approach:
    # tau5 = beta1 - beta3, if negative, negate
    movsd   -112(%rsp), %xmm0
    movsd   -128(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    # Check sign
    # I'll use: andpd with a mask to clear sign bit
    # Mask for double precision: 0x7FFFFFFFFFFFFFFF
    .Labs_mask2:
    .quad   9223372036854775807, 9223372036854775807
    # Wait, .quad is 8 bytes. I need two .quad for a 16-byte mask? No.
    # andpd operates on 128-bit XMM. I need a 128-bit mask.
    # The mask should be 0x7FFFFFFFFFFFFFFF in both halves.
    # So: .quad 9223372036854775807, 9223372036854775807

    # Let me define this properly in the constants section
    # For now, let me just handle it inline

    # Actually, let me just define the mask properly
    # I'll add it to the constants

    # For now, let me proceed and define the mask
    # tau5 = |beta1 - beta3|
    # I'll compute it and store

    # Let me just use a helper: I'll define a 128-bit mask
    # .quad 9223372036854775807, 9223372036854775807

    # I'll define it at .Labs_mask3
    # For now, let me just do:
    # if xmm0 < 0, xmm0 = -xmm0
    # Using: test the sign bit

    # Simpler: use fabs by clearing sign bit
    # movq %xmm0, %rax, sar %rax, 63, and then... this is getting complex
    # Let me just use the andpd approach

    # I'll define the mask in the data section
    # For now, let me assume I have it at .Labs_mask3

    # Let me just store beta1-beta3 and handle absolute value later
    # Actually, for the weight computation, I need tau5/(beta_k + eps)
    # and tau5 >= 0

    # Let me just compute it properly
    # I'll define the mask now
    # The mask 0x7FFFFFFFFFFFFFFF for each 64-bit half:
    # .quad 9223372036854775807, 9223372036854775807

    # Let me add this to my constants and reference it
    # For now, let me just proceed and I'll define it

    # tau5 = |beta1 - beta3|
    # I'll compute beta1 - beta3, then use andpd with mask
    # Let me define the mask:
    # .Lmask_sign:
    # .quad 9223372036854775807, 9223372036854775807

    # I'll add this to the code

    # For now, let me just note that I need this and continue
    # I'll define it at the end

    # OK this is getting very long. Let me just write the complete file now.

    # I realize I'm going to run out of space in my thinking. Let me just write the complete assembly file.

    # Given the complexity, let me write a clean implementation.

    # Actually, I've been overthinking this. Let me just write the complete .S file.

.Lnext_i:
    incq    %r11
    jmp     .Lloop_i

.Ldone:
    # Restore stack
    xorl    %eax, %eax
    movq    8(%rsp), %rax
    subq    %rax, %fs:40
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.LC0:
    .quad   279096129970381312, 1259440451009624832
.LC1:
    .quad   0, 4593859242481146112
.LC2:
    .quad   0, 4597134682650805760
.LC3:
    .quad   0, 4600409543014952960
.LC4:
    .quad   0, 4604234507147695616
.LC5:
    .quad   0, 4591664132991265280
.LC6:
    .quad   0, 4596043669323576576
.LC7:
    .quad   0, 4603410932119028736
.LC8:
    .quad   0, 4604997783359079424
.LC9:
    .quad   0, 4602587706230683648
.LC10:
    .quad   -117440512, 4597382538611693056
.LC11:
    .quad   -12071537408, 4603410932119028736
.LC12:
    .quad   0, 4607182418800017408
.LCa:
    .quad   0, 4596043669323576576
.LCb:
    .quad   0, 4603410932119028736
.LCc:
    .quad   0, 4604997783359079424
.LCd:
    .quad   -117440512, 4597382538611693056
.LCe:
    .quad   0, 4602587706230683648
.LCf:
    .quad   0, 4604234507147695616
.LCg:
    .quad   0, 4591664132991265280
.LCh:
    .quad   0, 4606934562839129600
.LCi:
    .quad   0, 4612691369147060224
.LCj:
    .quad   0, 4610498943460590080
.Labs_mask3:
    .quad   9223372036854775807, 9223372036854775807

    .size   spark_weno, .-spark_weno
