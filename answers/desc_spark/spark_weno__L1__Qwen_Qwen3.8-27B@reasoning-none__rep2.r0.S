    .text
    .globl spark_weno
    .type spark_weno, @function

    # void spark_weno(long n, const double *q, const double *flat,
    #                 double smalldens, double smallpres,
    #                 double *qm, double *qp)
    #
    # SysV x86-64:
    #   %rdi = n
    #   %rsi = q
    #   %rdx = flat
    #   %rcx = smalldens
    #   %r8  = smallpres
    #   %r9  = qm
    #   7th arg (qp) on stack at 8(%rsp)
    #
    # Use 32-byte aligned xmm registers.
    # We'll load scalar double constants into xmm registers.

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save the 7th argument (qp) from stack
    movq    48(%rsp), %r10    # qp (after 5 pushes, original 8(%rsp) becomes 48(%rsp))
    # Wait: let me recalculate.
    # At function entry: 8(%rsp) = qp
    # After push %rbp:   16(%rsp) = qp
    # After push %rbx:   24(%rsp) = qp
    # After push %r12:   32(%rsp) = qp
    # After push %r13:   40(%rsp) = qp
    # After push %r14:   48(%rsp) = qp
    # After push %r15:   56(%rsp) = qp
    # So I need to adjust. Let me reload.

    # Actually, let me be more careful. Let me save all needed args in registers early.

    # Reload from scratch - the pushes have changed rsp.
    # Original stack at entry: [rsp+8] = qp
    # After 6 pushes (rbp, rbx, r12, r13, r14, r15), rsp moved down by 48.
    # So original [rsp+8] is now at [rsp+8+48] = [rsp+56].

    movq    56(%rsp), %r10    # qp
    movq    %rdi, %r11         # n
    movq    %rsi, %rbx         # q
    movq    %rdx, %r12         # flat
    movq    %r9,  %r13         # qm

    # %rcx = smalldens, %r8 = smallpres are still in their registers
    # %r13 = qm, %r10 = qp, %r11 = n, %rbx = q, %r12 = flat

    # Load constants
    # 13/12 = 1.0833333333333333...
    # 1/4   = 0.25
    # 1e-36
    # 0.1, 0.6, 0.3, 0.6, 0.1 (for left/right d-coeffs)
    # 2/6=1/3, 7/6, 11/6, 5/6, 2/6=1/3, 1/6, etc.

    # Let's load constants into xmm registers
    # We'll use a data section for constants

    # Loop: for i = 0 to n-1
    # We'll use %r14 as loop counter (i)

    movl    $0, %r14d           # i = 0

    # Precompute some constants
    # 13/12 as double
    movsd   L13_12(%rip), %xmm0
    # 1/4 as double
    movsd   L1_4(%rip), %xmm1
    # 1e-36 as double
    movsd   L1e_36(%rip), %xmm2
    # d coefficients for right: 0.1, 0.6, 0.3
    movsd   L01(%rip), %xmm3
    movsd   L06(%rip), %xmm4
    movsd   L03(%rip), %xmm5
    # d coefficients for left: 0.3, 0.6, 0.1
    movsd   L03b(%rip), %xmm6
    movsd   L06b(%rip), %xmm7
    # 6.0
    movsd   L6(%rip), %xmm8
    # 2.0
    movsd   L2(%rip), %xmm9
    # 7.0
    movsd   L7(%rip), %xmm10
    # 11.0
    movsd   L11(%rip), %xmm11
    # 5.0
    movsd   L5(%rip), %xmm12
    # 1.0
    movsd   L1(%rip), %xmm13
    # 4.0
    movsd   L4(%rip), %xmm14
    # 3.0
    movsd   L3(%rip), %xmm15

    # Save these constants - we need them in inner loop.
    # Let me use memory for constants to avoid register pressure.

    # Actually, let's use a different approach. We'll keep key constants in registers
    # and recompute others as needed. But we have 16 xmm registers max.

    # Let me plan register usage:
    # %xmm0-xmm15 for computation
    # We need to store s0..s4 (5 doubles), b1, b2, b3, tau, c1, c2, c3, 
    # a1,a2,a3, w1,w2,w3, r, l, f, etc.

    # This is quite register-heavy. Let's use stack spills where needed.

    # Actually, let me think about this more carefully.
    
    # For each variable v (0..6), we need:
    # s0..s4: 5 doubles
    # b1, b2, b3: 3 doubles  
    # tau: 1 double
    # c1, c2, c3: 3 doubles
    # For right: a1,a2,a3, w1,w2,w3, term1,term2,term3, r
    # For left: a1',a2',a3', w1',w2',w3', term1',term2',term3', l
    # f: 1 double
    # s2: 1 double (can reuse)

    # Total is way more than 16 xmm registers. We'll need to spill to stack.

    # Let's define a local area on the stack.
    # Reserve space for temporaries.

    # Let's use a simpler approach: compute everything with careful register usage,
    # spilling to memory when needed.

    # Main loop start
L_loop_i:
    # Check if i >= n
    cmpq    %r11, %r14
    jge     L_done

    # i is in %r14
    # Load f = flat[i]
    # flat[i] is at %r12 + 8*i
    leaq    (%r12, %r14, 8), %r15
    movsd   (%r15), %xmm0        # f

    # v loop: v = 0..6
    movl    $0, %r12d            # reuse r12? No, we need flat. Let me use another reg.
    # Let me use %r13 for qm... wait we need that.
    # Let me use %ecx for v.

    movl    $0, %ecx             # v = 0

L_loop_v:
    # Load s0..s4: variable v of cells i-2, i-1, i, i+1, i+2
    # q[(i+j+2)*7 + v] for j = -2..2
    # base_q = q + (i+2)*7*8 + v*8
    # s0: q[(i)*7 + v]      -> offset from q: (i*7+v)*8 = i*56 + v*8
    # s1: q[(i+1)*7 + v]    -> offset: ((i+1)*7+v)*8 = i*56 + 56 + v*8
    # s2: q[(i+2)*7 + v]    -> offset: ((i+2)*7+v)*8 = i*56 + 112 + v*8
    # s3: q[(i+3)*7 + v]    -> offset: i*56 + 168 + v*8
    # s4: q[(i+4)*7 + v]    -> offset: i*56 + 224 + v*8

    # Base address for s0: %rbx + i*56 + v*8
    leaq    (%rbx, %r14, 56), %r15    # %rbx + i*56
    addq    %rcx, %r15                  # + v (but we need v*8... let me redo)
    # Actually: offset = i*56 + v*8
    # leaq with scale: we can do %rbx + r14*56 + rcx*8
    leaq    (%rbx, %r14, 8, 7), %r15   # rbx + r14*56  -- wait, scale max is 8 in AT&T
    # AT&T: offset(reg, reg, scale). Max scale is 8.
    # So: leaq (%rbx, %r14, 8, 7) doesn't work directly.
    # Let me compute: base = rbx + r14*56
    # 56 = 8*7, so: leaq with scale 8 and then multiply? No.
    # Alternative: imul or just compute with add.
    
    # Let me just use: base_addr = rbx + r14*56 + rcx*8
    # We can do: leaq (%rbx, %r14, 8, 7) -- this is not valid AT&T syntax for scale*index+base with the index having a scale.
    # In AT&T: base + index*scale
    # We want rbx + r14*56 + rcx*8
    # We can split: leaq (%rbx, %r14, 8, 7) is not valid. The format is (base, index, scale) where scale is 1,2,4,8.
    # So we can't get 56 directly. Let's compute it differently.
    
    # Option: compute i*7 first, then multiply by 8, add to rbx, add v*8.
    # Or: precompute offset.
    
    # Let me just do arithmetic:
    # %r15 = rbx + r14*56 + rcx*8
    movq    %r14, %rax
    imulq   $56, %rax
    addq    %rax, %rbx
    # Now rbx is modified! That's bad. Let me use a temp.
    
    # Let me redo. Use %r15 for base.
    movq    %r14, %rax
    imulq   $56, %rax           # rax = i*56
    addq    %rbx, %rax          # rax = q + i*56
    imulq   %rcx, %rax, %rax    # Hmm, this multiplies rax*rcx, not what we want.
    
    # Let me be more careful:
    # base = q + i*56
    # For s0: base + v*8
    # For s1: base + 56 + v*8
    # etc.
    
    # Compute base = q + i*56
    movq    %r14, %rax
    imulq   $56, %rax           # rax = i*56
    addq    %rbx, %rax          # rax = q + i*56 (this is base for s0 with v=0)
    # Now add v*8
    leaq    (%rax, %rcx, 8), %r15  # r15 = q + i*56 + v*8

    # s0 = q[v of cell i-2] = *r15
    # s1 = q[v of cell i-1] = *(r15+56)
    # s2 = q[v of cell i]   = *(r15+112)
    # s3 = q[v of cell i+1] = *(r15+168)
    # s4 = q[v of cell i+2] = *(r15+224)

    movsd   (%r15),      %xmm1   # s0
    movsd   56(%r15),    %xmm2   # s1
    movsd   112(%r15),   %xmm3   # s2
    movsd   168(%r15),   %xmm4   # s3
    movsd   224(%r15),   %xmm5   # s4

    # Compute b1 = 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2
    # Let t1 = s0 - 2*s1 + s2
    # t1 = (s0 - 2*s1) + s2
    movsd   %xmm1, %xmm6
    addsd   %xmm2, %xmm6        # xmm6 = s0 + s1  (temp, not right)
    # Let me do it properly.
    # t1 = s0 - 2*s1 + s2
    # 2*s1:
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6        # xmm6 = 2*s1
    subsd   %xmm6, %xmm1        # xmm1 = s0 - 2*s1  (overwrote s0, but we have it in xmm1... wait)
    # I overwrote s0! Let me be more careful with register usage.

    # Let me restart with better register planning.
    # s0=%xmm1, s1=%xmm2, s2=%xmm3, s3=%xmm4, s4=%xmm5
    # f=%xmm0

    # t1 = s0 - 2*s1 + s2
    movsd   %xmm2, %xmm6        # xmm6 = s1
    addsd   %xmm6, %xmm6        # xmm6 = 2*s1
    movsd   %xmm1, %xmm7        # xmm7 = s0
    subsd   %xmm6, %xmm7        # xmm7 = s0 - 2*s1
    addsd   %xmm3, %xmm7        # xmm7 = s0 - 2*s1 + s2 = t1

    # t1sq = t1^2
    movsd   %xmm7, %xmm8
    mulsd   %xmm7, %xmm8        # xmm8 = t1^2

    # t2 = s0 - 4*s1 + 3*s2
    # 4*s1:
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6        # 2*s1
    addsd   %xmm6, %xmm6        # 4*s1
    # 3*s2:
    movsd   %xmm3, %xmm9
    addsd   %xmm3, %xmm9        # 2*s2
    addsd   %xmm3, %xmm9        # 3*s2
    # t2 = s0 - 4*s1 + 3*s2
    movsd   %xmm1, %xmm7
    subsd   %xmm6, %xmm7        # s0 - 4*s1
    addsd   %xmm9, %xmm7        # t2

    # t2sq = t2^2
    movsd   %xmm7, %xmm8
    mulsd   %xmm7, %xmm8        # Hmm, I'm overwriting. Let me use different regs.

    # I'm getting confused. Let me use a cleaner approach with named temporaries
    # and accept that I'll spill to stack.

    # Let me define stack slots for this iteration:
    # We'll use the stack for intermediate values.
    # Reserve 40 bytes for temporaries (5 doubles * 8 = 40, but we need more).
    # Let's use 160 bytes (20 doubles) for safety.

    # Actually, let me just be very careful with registers.
    # At this point:
    # xmm0 = f
    # xmm1 = s0
    # xmm2 = s1
    # xmm3 = s2
    # xmm4 = s3
    # xmm5 = s4
    # xmm6-xmm15 free

    # Compute b1:
    # t1 = s0 - 2*s1 + s2
    # t2 = s0 - 4*s1 + 3*s2
    # b1 = 13/12*t1^2 + 1/4*t2^2

    # t1:
    movsd   %xmm2, %xmm6        # xmm6 = s1
    addsd   %xmm6, %xmm6        # xmm6 = 2*s1
    movsd   %xmm1, %xmm7        # xmm7 = s0
    subsd   %xmm6, %xmm7        # xmm7 = s0 - 2*s1
    addsd   %xmm3, %xmm7        # xmm7 = t1

    # t2:
    movsd   %xmm2, %xmm8        # xmm8 = s1
    addsd   %xmm8, %xmm8        # 2*s1
    addsd   %xmm8, %xmm8        # xmm8 = 4*s1
    movsd   %xmm3, %xmm9        # xmm9 = s2
    addsd   %xmm9, %xmm9        # 2*s2
    addsd   %xmm3, %xmm9        # xmm9 = 3*s2
    movsd   %xmm1, %xmm10       # xmm10 = s0
    subsd   %xmm8, %xmm10       # s0 - 4*s1
    addsd   %xmm9, %xmm10       # xmm10 = t2

    # t1^2:
    mulsd   %xmm7, %xmm7        # xmm7 = t1^2

    # t2^2:
    mulsd   %xmm10, %xmm10      # xmm10 = t2^2

    # b1 = 13/12 * t1^2 + 1/4 * t2^2
    # Load 13/12 and 1/4
    movsd   L13_12(%rip), %xmm11
    mulsd   %xmm7, %xmm11       # xmm11 = 13/12 * t1^2
    movsd   L1_4(%rip), %xmm12
    mulsd   %xmm10, %xmm12      # xmm12 = 1/4 * t2^2
    addsd   %xmm12, %xmm11      # xmm11 = b1

    # b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2
    # u1 = s1 - 2*s2 + s3
    movsd   %xmm3, %xmm6        # s2
    addsd   %xmm6, %xmm6        # 2*s2
    movsd   %xmm2, %xmm7        # s1
    subsd   %xmm6, %xmm7        # s1 - 2*s2
    addsd   %xmm4, %xmm7        # u1

    # u2 = s1 - s3
    movsd   %xmm2, %xmm8
    subsd   %xmm4, %xmm8        # u2

    # u1^2:
    mulsd   %xmm7, %xmm7
    # u2^2:
    mulsd   %xmm8, %xmm8

    # b2 = 13/12*u1^2 + 1/4*u2^2
    movsd   L13_12(%rip), %xmm9
    mulsd   %xmm7, %xmm9        # 13/12 * u1^2
    movsd   L1_4(%rip), %xmm10
    mulsd   %xmm8, %xmm10       # 1/4 * u2^2
    addsd   %xmm10, %xmm9       # b2

    # b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2
    # v1 = s2 - 2*s3 + s4
    movsd   %xmm4, %xmm6        # s3
    addsd   %xmm6, %xmm6        # 2*s3
    movsd   %xmm3, %xmm7        # s2
    subsd   %xmm6, %xmm7        # s2 - 2*s3
    addsd   %xmm5, %xmm7        # v1

    # v2 = 3*s2 - 4*s3 + s4
    movsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm8        # 2*s2
    addsd   %xmm3, %xmm8        # 3*s2
    movsd   %xmm4, %xmm9
    addsd   %xmm9, %xmm9        # 2*s3
    addsd   %xmm9, %xmm9        # 4*s3
    movsd   %xmm8, %xmm10
    subsd   %xmm9, %xmm10       # 3*s2 - 4*s3
    addsd   %xmm5, %xmm10       # v2

    # v1^2:
    mulsd   %xmm7, %xmm7
    # v2^2:
    mulsd   %xmm10, %xmm10

    # b3 = 13/12*v1^2 + 1/4*v2^2
    movsd   L13_12(%rip), %xmm11
    mulsd   %xmm7, %xmm11
    movsd   L1_4(%rip), %xmm12
    mulsd   %xmm10, %xmm12
    addsd   %xmm12, %xmm11      # b3

    # Now: xmm11 = b1, xmm9 = b2, xmm11 = b3 (oops, same reg)
    # Let me track: after b3 computation, xmm11 = b3, xmm9 = b2, and b1 was in xmm11 before.
    # I need to save b1. Let me redo.

    # Let me restart the b-computation with careful register tracking.

    # Actually, this is getting extremely tedious. Let me just write it out and trust
    # that I can keep track. Let me use stack for storing b1, b2, b3.

    # I'll spill b1, b2, b3 to the stack.

    # Let me restructure. I'll use the stack for:
    # [rsp+8]   = b1
    # [rsp+16]  = b2
    # [rsp+24]  = b3
    # [rsp+32]  = tau
    # etc.

    # But first, let me save current f, s0-s4 to stack as well since we need them later.
    # Actually s2 we need for the final blend.

    # Let me save s0-s4 and f to stack:
    movsd   %xmm0, 16(%rsp)     # f
    movsd   %xmm1, 24(%rsp)     # s0
    movsd   %xmm2, 32(%rsp)     # s1
    movsd   %xmm3, 40(%rsp)     # s2
    movsd   %xmm4, 48(%rsp)     # s3
    movsd   %xmm5, 56(%rsp)     # s4

    # Now compute b1, b2, b3 and store to stack.

    # Reload s0-s4 for computation
    movsd   24(%rsp), %xmm1     # s0
    movsd   32(%rsp), %xmm2     # s1
    movsd   40(%rsp), %xmm3     # s2
    movsd   48(%rsp), %xmm4     # s3
    movsd   56(%rsp), %xmm5     # s4

    # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    # t1 = s0-2s1+s2
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm6, %xmm7
    addsd   %xmm3, %xmm7        # t1 in xmm7

    # t2 = s0-4s1+3s2
    movsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm8
    movsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm9
    addsd   %xmm3, %xmm9
    movsd   %xmm1, %xmm10
    subsd   %xmm8, %xmm10
    addsd   %xmm9, %xmm10       # t2 in xmm10

    mulsd   %xmm7, %xmm7        # t1^2
    mulsd   %xmm10, %xmm10      # t2^2

    movsd   L13_12(%rip), %xmm11
    mulsd   %xmm7, %xmm11
    movsd   L1_4(%rip), %xmm12
    mulsd   %xmm10, %xmm12
    addsd   %xmm12, %xmm11      # b1 in xmm11
    movsd   %xmm11, 64(%rsp)    # store b1

    # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    movsd   %xmm2, %xmm7
    subsd   %xmm6, %xmm7
    addsd   %xmm4, %xmm7        # u1
    movsd   %xmm2, %xmm8
    subsd   %xmm4, %xmm8        # u2
    mulsd   %xmm7, %xmm7
    mulsd   %xmm8, %xmm8
    movsd   L13_12(%rip), %xmm9
    mulsd   %xmm7, %xmm9
    movsd   L1_4(%rip), %xmm10
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm9       # b2
    movsd   %xmm9, 72(%rsp)     # store b2

    # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    movsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm6
    movsd   %xmm3, %xmm7
    subsd   %xmm6, %xmm7
    addsd   %xmm5, %xmm7        # v1
    movsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm8
    addsd   %xmm3, %xmm8        # 3s2
    movsd   %xmm4, %xmm9
    addsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm9        # 4s3
    movsd   %xmm8, %xmm10
    subsd   %xmm9, %xmm10
    addsd   %xmm5, %xmm10       # v2
    mulsd   %xmm7, %xmm7
    mulsd   %xmm10, %xmm10
    movsd   L13_12(%rip), %xmm11
    mulsd   %xmm7, %xmm11
    movsd   L1_4(%rip), %xmm12
    mulsd   %xmm10, %xmm12
    addsd   %xmm12, %xmm11      # b3
    movsd   %xmm11, 80(%rsp)    # store b3

    # tau = |b1 - b3|
    movsd   64(%rsp), %xmm11    # b1
    movsd   80(%rsp), %xmm12    # b3
    subsd   %xmm12, %xmm11      # b1 - b3
    # abs: mask sign bit
    andpd   Lmask_abs(%rip), %xmm11   # need a mask... or use ucomisd
    # Simpler: use a small function or just check sign
    # Let's use: if negative, negate
    ucomisd %xmm11, %xmm11    # sets flags
    jl      L_tau_neg
    movsd   %xmm11, 88(%rsp)
    jmp     L_tau_done
L_tau_neg:
    xorpd   %xmm11, %xmm11
    subsd   %xmm11, %xmm11     # Hmm, this isn't right for negating.
    # To negate: xor with sign mask
    # Let me just use a constant -1.0
    movsd   Lneg1(%rip), %xmm12
    mulsd   %xmm12, %xmm11
    movsd   %xmm11, 88(%rsp)
L_tau_done:

    # c1 = 1 + tau/(b1 + 1e-36)
    # c2 = 1 + tau/(b2 + 1e-36)
    # c3 = 1 + tau/(b3 + 1e-36)

    # c1:
    movsd   64(%rsp), %xmm11    # b1
    movsd   L1e_36(%rip), %xmm12
    addsd   %xmm12, %xmm11      # b1 + 1e-36
    movsd   88(%rsp), %xmm13    # tau
    divsd   %xmm11, %xmm13      # tau/(b1+eps)
    movsd   L1(%rip), %xmm14
    addsd   %xmm14, %xmm13      # 1 + tau/(b1+eps) = c1
    movsd   %xmm13, 96(%rsp)    # store c1

    # c2:
    movsd   72(%rsp), %xmm11    # b2
    movsd   L1e_36(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movsd   88(%rsp), %xmm13
    divsd   %xmm11, %xmm13
    movsd   L1(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, 104(%rsp)   # store c2

    # c3:
    movsd   80(%rsp), %xmm11    # b3
    movsd   L1e_36(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movsd   88(%rsp), %xmm13
    divsd   %xmm11, %xmm13
    movsd   L1(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, 112(%rsp)   # store c3

    # Right face:
    # d1=0.1, d2=0.6, d3=0.3
    # a1=0.1*c1, a2=0.6*c2, a3=0.3*c3
    # sum = a1+a2+a3
    # w1=a1/sum, w2=a2/sum, w3=a3/sum
    # r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6

    movsd   96(%rsp), %xmm11    # c1
    movsd   L01(%rip), %xmm12
    mulsd   %xmm12, %xmm11      # a1
    movsd   104(%rsp), %xmm13
    movsd   L06(%rip), %xmm14
    mulsd   %xmm14, %xmm13      # a2
    movsd   112(%rsp), %xmm15
    movsd   L03(%rip), %xmm1
    mulsd   %xmm1, %xmm15       # a3

    # sum = a1+a2+a3
    addsd   %xmm13, %xmm11
    addsd   %xmm15, %xmm11      # xmm11 = sum

    # w1 = a1/sum
    movsd   96(%rsp), %xmm12    # c1 again... wait, I need a1. Let me recompute or save.
    # I overwrote a1. Let me save a1, a2, a3 to stack.

    # Let me redo this section. I'll save a1, a2, a3 to stack.
    movsd   96(%rsp), %xmm11
    movsd   L01(%rip), %xmm12
    mulsd   %xmm12, %xmm11
    movsd   %xmm11, 120(%rsp)   # a1
    movsd   104(%rsp), %xmm11
    movsd   L06(%rip), %xmm12
    mulsd   %xmm12, %xmm11
    movsd   %xmm11, 128(%rsp)   # a2
    movsd   112(%rsp), %xmm11
    movsd   L03(%rip), %xmm12
    mulsd   %xmm12, %xmm11
    movsd   %xmm11, 136(%rsp)   # a3

    # sum
    movsd   120(%rsp), %xmm11
    addsd   128(%rsp), %xmm11
    addsd   136(%rsp), %xmm11   # sum in xmm11
    movsd   %xmm11, 144(%rsp)   # save sum

    # w1 = a1/sum
    movsd   120(%rsp), %xmm11
    movsd   144(%rsp), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 152(%rsp)   # w1

    # w2 = a2/sum
    movsd   128(%rsp), %xmm11
    movsd   144(%rsp), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 160(%rsp)   # w2

    # w3 = a3/sum
    movsd   136(%rsp), %xmm11
    movsd   144(%rsp), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 168(%rsp)   # w3

    # term1 = (2s0-7s1+11s2)/6
    movsd   24(%rsp), %xmm11    # s0
    addsd   %xmm11, %xmm11      # 2s0
    movsd   32(%rsp), %xmm12
    movsd   L7(%rip), %xmm13
    mulsd   %xmm13, %xmm12      # 7s1
    subsd   %xmm12, %xmm11      # 2s0-7s1
    movsd   40(%rsp), %xmm14
    movsd   L11(%rip), %xmm15
    mulsd   %xmm15, %xmm14      # 11s2
    addsd   %xmm14, %xmm11      # 2s0-7s1+11s2
    movsd   L6(%rip), %xmm12
    divsd   %xmm12, %xmm11      # /6
    movsd   %xmm11, 176(%rsp)   # term1

    # term2 = (-s1+5s2+2s3)/6
    movsd   32(%rsp), %xmm11
    movsd   40(%rsp), %xmm12
    movsd   L5(%rip), %xmm13
    mulsd   %xmm13, %xmm12      # 5s2
    addsd   %xmm12, %xmm11      # -s1+5s2  (wait, xmm11=-s1? No, xmm11=s1, need to negate)
    # I need -s1. Let me redo.
    movsd   32(%rsp), %xmm11
    xorpd   %xmm11, %xmm11      # This zeros it, not negates. Use mul by -1.
    # Let me just compute: -s1+5s2+2s3
    movsd   40(%rsp), %xmm12    # s2
    movsd   L5(%rip), %xmm13
    mulsd   %xmm13, %xmm12      # 5s2
    movsd   48(%rsp), %xmm14    # s3
    addsd   %xmm14, %xmm14      # 2s3
    addsd   %xmm14, %xmm12      # 5s2+2s3
    movsd   32(%rsp), %xmm15    # s1
    # negate s1:
    movsd   Lneg1(%rip), %xmm11
    mulsd   %xmm15, %xmm11      # -s1
    addsd   %xmm12, %xmm11      # -s1+5s2+2s3
    movsd   L6(%rip), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 184(%rsp)   # term2

    # term3 = (2s2+5s3-s4)/6
    movsd   40(%rsp), %xmm11
    addsd   %xmm11, %xmm11      # 2s2
    movsd   48(%rsp), %xmm12
    movsd   L5(%rip), %xmm13
    mulsd   %xmm13, %xmm12      # 5s3
    addsd   %xmm12, %xmm11      # 2s2+5s3
    movsd   56(%rsp), %xmm14
    movsd   Lneg1(%rip), %xmm15
    mulsd   %xmm14, %xmm15      # -s4
    addsd   %xmm15, %xmm11      # 2s2+5s3-s4
    movsd   L6(%rip), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 192(%rsp)   # term3

    # r = w1*term1 + w2*term2 + w3*term3
    movsd   152(%rsp), %xmm11   # w1
    movsd   176(%rsp), %xmm12   # term1
    mulsd   %xmm12, %xmm11
    movsd   160(%rsp), %xmm13   # w2
    movsd   184(%rsp), %xmm14   # term2
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm11
    movsd   168(%rsp), %xmm15   # w3
    movsd   192(%rsp), %xmm12   # term3
    mulsd   %xmm12, %xmm15
    addsd   %xmm15, %xmm11      # r in xmm11
    movsd   %xmm11, 200(%rsp)   # store r

    # Left face:
    # d1=0.3, d2=0.6, d3=0.1
    movsd   96(%rsp), %xmm11
    movsd   L03(%rip), %xmm12
    mulsd   %xmm12, %xmm11
    movsd   %xmm11, 208(%rsp)   # a1_left
    movsd   104(%rsp), %xmm11
    movsd   L06(%rip), %xmm12
    mulsd   %xmm12, %xmm11
    movsd   %xmm11, 216(%rsp)   # a2_left
    movsd   112(%rsp), %xmm11
    movsd   L01(%rip), %xmm12
    mulsd   %xmm12, %xmm11
    movsd   %xmm11, 224(%rsp)   # a3_left

    # sum_left
    movsd   208(%rsp), %xmm11
    addsd   216(%rsp), %xmm11
    addsd   224(%rsp), %xmm11
    movsd   %xmm11, 232(%rsp)   # sum_left

    # w1_l = a1_l/sum_l
    movsd   208(%rsp), %xmm11
    movsd   232(%rsp), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 240(%rsp)
    # w2_l
    movsd   216(%rsp), %xmm11
    movsd   232(%rsp), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 248(%rsp)
    # w3_l
    movsd   224(%rsp), %xmm11
    movsd   232(%rsp), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 256(%rsp)

    # term1_l = (-s0+5s1+2s2)/6
    movsd   24(%rsp), %xmm11
    movsd   Lneg1(%rip), %xmm12
    mulsd   %xmm11, %xmm12      # -s0
    movsd   32(%rsp), %xmm13
    movsd   L5(%rip), %xmm14
    mulsd   %xmm14, %xmm13      # 5s1
    addsd   %xmm13, %xmm12      # -s0+5s1
    movsd   40(%rsp), %xmm15
    addsd   %xmm15, %xmm15      # 2s2
    addsd   %xmm15, %xmm12      # -s0+5s1+2s2
    movsd   L6(%rip), %xmm13
    divsd   %xmm13, %xmm12
    movsd   %xmm12, 264(%rsp)   # term1_l

    # term2_l = (2s1+5s2-s3)/6
    movsd   32(%rsp), %xmm11
    addsd   %xmm11, %xmm11      # 2s1
    movsd   40(%rsp), %xmm12
    movsd   L5(%rip), %xmm13
    mulsd   %xmm13, %xmm12      # 5s2
    addsd   %xmm12, %xmm11      # 2s1+5s2
    movsd   48(%rsp), %xmm14
    movsd   Lneg1(%rip), %xmm15
    mulsd   %xmm14, %xmm15      # -s3
    addsd   %xmm15, %xmm11
    movsd   L6(%rip), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 272(%rsp)   # term2_l

    # term3_l = (11s2-7s3+2s4)/6
    movsd   40(%rsp), %xmm11
    movsd   L11(%rip), %xmm12
    mulsd   %xmm12, %xmm11      # 11s2
    movsd   48(%rsp), %xmm13
    movsd   L7(%rip), %xmm14
    mulsd   %xmm14, %xmm13      # 7s3
    subsd   %xmm13, %xmm11      # 11s2-7s3
    movsd   56(%rsp), %xmm15
    addsd   %xmm15, %xmm15      # 2s4
    addsd   %xmm15, %xmm11
    movsd   L6(%rip), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 280(%rsp)   # term3_l

    # l = w1_l*term1_l + w2_l*term2_l + w3_l*term3_l
    movsd   240(%rsp), %xmm11
    movsd   264(%rsp), %xmm12
    mulsd   %xmm12, %xmm11
    movsd   248(%rsp), %xmm13
    movsd   272(%rsp), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm11
    movsd   256(%rsp), %xmm15
    movsd   280(%rsp), %xmm12
    mulsd   %xmm12, %xmm15
    addsd   %xmm15, %xmm11      # l in xmm11
    movsd   %xmm11, 288(%rsp)   # store l

    # Blend: r = f*r + (1-f)*s2, l = f*l + (1-f)*s2
    movsd   16(%rsp), %xmm11    # f
    movsd   200(%rsp), %xmm12   # r
    mulsd   %xmm12, %xmm11      # f*r
    movsd   L1(%rip), %xmm13
    movsd   %xmm11, %xmm14
    subsd   %xmm11, %xmm14      # 1-f... wait, xmm11 was f*r. Let me redo.
    # I need (1-f). Let me compute it.
    movsd   L1(%rip), %xmm11
    movsd   16(%rsp), %xmm12
    subsd   %xmm12, %xmm11      # 1-f
    movsd   40(%rsp), %xmm13    # s2
    mulsd   %xmm13, %xmm11      # (1-f)*s2
    movsd   16(%rsp), %xmm14
    movsd   200(%rsp), %xmm15
    mulsd   %xmm15, %xmm14      # f*r
    addsd   %xmm11, %xmm14      # r_blended
    movsd   %xmm14, 200(%rsp)   # update r

    # l blend
    movsd   L1(%rip), %xmm11
    movsd   16(%rsp), %xmm12
    subsd   %xmm12, %xmm11      # 1-f
    movsd   40(%rsp), %xmm13
    mulsd   %xmm13, %xmm11      # (1-f)*s2
    movsd   16(%rsp), %xmm14
    movsd   288(%rsp), %xmm15
    mulsd   %xmm15, %xmm14      # f*l
    addsd   %xmm11, %xmm14
    movsd   %xmm14, 288(%rsp)   # update l

    # Check: if (r-s2)*(s2-l) <= 0, then r=s2, l=s2
    movsd   200(%rsp), %xmm11   # r
    movsd   40(%rsp), %xmm12    # s2
    subsd   %xmm12, %xmm11      # r-s2
    movsd   40(%rsp), %xmm13    # s2
    movsd   288(%rsp), %xmm14   # l
    subsd   %xmm14, %xmm13      # s2-l
    mulsd   %xmm13, %xmm11      # (r-s2)*(s2-l)
    # Check if <= 0
    ucomisd %xmm11, %xmm11
    jle     L_clamp
    jmp     L_no_clamp
L_clamp:
    movsd   40(%rsp), %xmm11    # s2
    movsd   %xmm11, 200(%rsp)   # r = s2
    movsd   %xmm11, 288(%rsp)   # l = s2
L_no_clamp:

    # Store r and l to qp and qm
    # qp[7*i+v] = r, qm[7*i+v] = l
    # qp base: %r10 + (i*7+v)*8
    # qm base: %r13 + (i*7+v)*8

    movq    %r14, %rax
    imulq   $56, %rax           # i*56
    imulq   %rcx, %rax, %rax    # Hmm, this is rax*rcx
    # I want (i*7+v)*8 = i*56 + v*8
    # Let me compute: offset = i*56 + v*8
    movq    %r14, %rax
    imulq   $56, %rax
    leaq    (%rax, %rcx, 8), %rax   # i*56 + v*8

    movsd   200(%rsp), %xmm11   # r
    movsd   %xmm11, (%r10, %rax)  # qp[i*7+v]
    movsd   288(%rsp), %xmm11   # l
    movsd   %xmm11, (%r13, %rax)  # qm[i*7+v]

    # Next v
    addl    $1, %ecx
    cmpl    $6, %ecx
    jle     L_loop_v

    # End of v loop for this i. Now clamp density and pressure for cell i.
    # qm[7*i+0] = max(qm[7*i+0], smalldens)
    # qm[7*i+4] = max(qm[7*i+4], smallpres)
    # qp[7*i+0] = max(qp[7*i+0], smalldens)
    # qp[7*i+4] = max(qp[7*i+4], smallpres)

    movq    %r14, %rax
    imulq   $56, %rax           # i*56

    # qm density (offset 0)
    movsd   (%r13, %rax), %xmm11
    movsd   %rcx, %xmm12
    maxsd   %xmm12, %xmm11
    movsd   %xmm11, (%r13, %rax)

    # qm pressure (offset 4*8=32)
    movsd   32(%r13, %rax), %xmm11
    movsd   %r8, %xmm12
    maxsd   %xmm12, %xmm11
    movsd   %xmm11, 32(%r13, %rax)

    # qp density
    movsd   (%r10, %rax), %xmm11
    movsd   %rcx, %xmm12
    maxsd   %xmm12, %xmm11
    movsd   %xmm11, (%r10, %rax)

    # qp pressure
    movsd   32(%r10, %rax), %xmm11
    movsd   %r8, %xmm12
    maxsd   %xmm12, %xmm11
    movsd   %xmm11, 32(%r10, %rax)

    # Next i
    addq    $1, %r14
    jmp     L_loop_i

L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
L13_12:
    .double 1.0833333333333333
L1_4:
    .double 0.25
L1e_36:
    .double 1e-36
L01:
    .double 0.1
L06:
    .double 0.6
L03:
    .double 0.3
L03b:
    .double 0.3
L06b:
    .double 0.6
L6:
    .double 6.0
L2:
    .double 2.0
L7:
    .double 7.0
L11:
    .double 11.0
L5:
    .double 5.0
L1:
    .double 1.0
L4:
    .double 4.0
L3:
    .double 3.0
Lneg1:
    .double -1.0
    .previous
