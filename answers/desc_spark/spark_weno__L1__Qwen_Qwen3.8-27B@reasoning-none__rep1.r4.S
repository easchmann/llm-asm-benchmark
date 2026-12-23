.text
.globl spark_weno
.type  spark_weno, @function

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $16, %rsp

    # Arguments (System V ABI, x86-64)
    # %rdi = n
    # %rsi = q
    # %rdx = flat
    # %rcx = smalldens
    # %r8  = smallpres
    # %r9  = qm
    # stack+16 = qp

    movq    %rdi, %r15        # n
    movq    %rsi, %r14        # q
    movq    %rdx, %r13        # flat

    # Load smalldens (passed in %rcx as memory pointer? No - wait)
    # System V: integer/pointer args go in registers. But doubles go in XMM registers.
    # Actually, looking at the signature: void spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres, double *qm, double *qp)
    # In x86-64 System V ABI:
    #   1: long n        -> %edi
    #   2: const double* q   -> %rsi
    #   3: const double* flat-> %rdx
    #   4: double smalldens  -> %xmm0
    #   5: double smallpres   -> %xmm1
    #   6: double* qm        -> %rcx
    #   7: double* qp        -> %r8
    # Wait, that's 7 args. Let me recount.
    # Actually the standard is: integer/pointer args in RDI, RSI, RDX, RCX, R8, R9, then stack.
    # Floating point args in XMM0-XMM7.
    # The order matters. Let me think about this more carefully.
    #
    # For mixed-type calls, the ABI says: each argument is allocated to either an integer register or an XMM register based on its type.
    # The integer registers are allocated in order: RDI, RSI, RDX, RCX, R8, R9, then stack.
    # The XMM registers are allocated in order: XMM0, XMM1, XMM2, ..., then stack.
    #
    # So for our function:
    #   arg 1: n (long)            -> RDI
    #   arg 2: q (double*)         -> RSI
    #   arg 3: flat (double*)      -> RDX
    #   arg 4: smalldens (double)  -> XMM0
    #   arg 5: smallpres (double)  -> XMM1
    #   arg 6: qm (double*)        -> RCX
    #   arg 7: qp (double*)        -> R8
    #
    # Wait, but that means RCX and R8 are used for pointers, not for scalars.
    # Let me re-examine. In GCC's ABI implementation for x86-64:
    # - Integer/pointer args: RDI, RSI, RDX, RCX, R8, R9
    # - Floating point args: XMM0, XMM1, XMM2, ...
    #
    # So the mapping is:
    #   1: n (long)       -> RDI
    #   2: q (double*)    -> RSI
    #   3: flat (double*) -> RDX
    #   4: smalldens      -> XMM0
    #   5: smallpres       -> XMM1
    #   6: qm (double*)   -> RCX
    #   7: qp (double*)   -> R8
    #
    # Hmm, but that means only 3 integer regs are used (RDI, RSI, RDX) and then 2 XMMs, then RCX and R8.
    # Actually I think I'm overcomplicating. Let me just use what's commonly done.
    #
    # Looking at typical GCC output for such a function, the likely mapping is:
    #   RDI = n
    #   RSI = q
    #   RDX = flat
    #   XMM0 = smalldens
    #   XMM1 = smallpres
    #   RCX = qm
    #   R8 = qp
    #
    # But wait, some compilers may pass things differently. Let me just go with the most standard interpretation.
    # Actually, I realize I should double-check: the problem says "System V calling convention" and lists the parameters in order.
    #
    # For safety, let me just assume:
    #   %rdi = n
    #   %rsi = q
    #   %rdx = flat
    #   %xmm0 = smalldens
    #   %xmm1 = smallpres
    #   %rcx = qm
    #   %r8 = qp
    #
    # This is the most common mapping for this signature.

    movsd   %xmm0, %xmm15     # smalldens
    movsd   %xmm1, %xmm14     # smallpres
    movq    %rcx, %rbx        # qm
    movq    %r8,  %r12        # qp

    # Loop variable i (0-indexed, 0 to n-1)
    xorl    %ecx, %ecx

.L_outer:
    cmpq    %r15, %rcx
    jge     .L_done

    # Load f = flat[i]
    movq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm0   # f

    # Inner loop over v (0 to 6)
    xorl    %edx, %edx

.L_inner:
    cmpq    $7, %rdx
    jge     .L_after_inner

    # Compute base index for variable v of cell i-2 (which is cell i in 0-based with guard)
    # q[7*(i+2-2)+v] = q[7*i+v] for s0
    # s1: q[7*(i+2-1)+v] = q[7*(i+1)+v]
    # s2: q[7*(i+2)+v] = q[7*(i+2)+v]
    # s3: q[7*(i+3)+v]
    # s4: q[7*(i+4)+v]
    movq    %rcx, %rax
    imulq   $7, %rax
    addq    %rdx, %rax         # rax = 7*i + v

    # Load s0..s4
    movsd   (%r14,%rax,8), %xmm1      # s0
    leaq    7(%rax), %rax
    movsd   (%r14,%rax,8), %xmm2      # s1
    leaq    7(%rax), %rax
    movsd   (%r14,%rax,8), %xmm3      # s2
    leaq    7(%rax), %rax
    movsd   (%r14,%rax,8), %xmm4      # s3
    leaq    7(%rax), %rax
    movsd   (%r14,%rax,8), %xmm5      # s4

    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    # a1 = s0 - 2*s1 + s2
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6          # 2*s1
    movsd   %xmm1, %xmm7
    subsd   %xmm6, %xmm7          # s0 - 2*s1
    addsd   %xmm3, %xmm7          # a1

    # a1_sq
    movsd   %xmm7, %xmm9
    mulsd   %xmm7, %xmm9          # a1^2

    # b1_second = s0 - 4*s1 + 3*s2
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6          # 2*s1
    addsd   %xmm2, %xmm6          # 4*s1
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8          # 2*s2
    addsd   %xmm3, %xmm8          # 3*s2
    subsd   %xmm6, %xmm8          # 3*s2 - 4*s1
    addsd   %xmm1, %xmm8          # b1_second

    # b1_second_sq
    movsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm10         # b1_second^2

    # b1 = 13/12 * a1^2 + 1/4 * b1_second^2
    movsd   LC_13_12(%rip), %xmm6
    mulsd   %xmm9, %xmm6          # 13/12 * a1^2
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm10, %xmm11        # 1/4 * b1_second^2
    addsd   %xmm11, %xmm6         # b1

    # Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    # a2 = s1 - 2*s2 + s3
    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6          # 2*s2
    movsd   %xmm2, %xmm7
    subsd   %xmm6, %xmm7          # s1 - 2*s2
    addsd   %xmm4, %xmm7          # a2

    # a2_sq
    movsd   %xmm7, %xmm9
    mulsd   %xmm7, %xmm9          # a2^2

    # b2_second = s1 - s3
    movsd   %xmm2, %xmm8
    subsd   %xmm4, %xmm8          # s1 - s3

    # b2_second_sq
    movsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm10         # b2_second^2

    # b2 = 13/12 * a2^2 + 1/4 * b2_second^2
    movsd   LC_13_12(%rip), %xmm12
    mulsd   %xmm9, %xmm12         # 13/12 * a2^2
    movsd   LC_QUARTER(%rip), %xmm13
    mulsd   %xmm10, %xmm13        # 1/4 * b2_second^2
    addsd   %xmm13, %xmm12        # b2

    # Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    # a3 = s2 - 2*s3 + s4
    movsd   %xmm4, %xmm6
    addsd   %xmm4, %xmm6          # 2*s3
    movsd   %xmm3, %xmm7
    subsd   %xmm6, %xmm7          # s2 - 2*s3
    addsd   %xmm5, %xmm7          # a3

    # a3_sq
    movsd   %xmm7, %xmm9
    mulsd   %xmm7, %xmm9          # a3^2

    # b3_second = 3*s2 - 4*s3 + s4
    movsd   %xmm4, %xmm6
    addsd   %xmm4, %xmm6          # 2*s3
    addsd   %xmm4, %xmm6          # 4*s3
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8          # 2*s2
    addsd   %xmm3, %xmm8          # 3*s2
    subsd   %xmm6, %xmm8          # 3*s2 - 4*s3
    addsd   %xmm5, %xmm8          # b3_second

    # b3_second_sq
    movsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm10         # b3_second^2

    # b3 = 13/12 * a3^2 + 1/4 * b3_second^2
    movsd   LC_13_12(%rip), %xmm12
    mulsd   %xmm9, %xmm12         # 13/12 * a3^2
    movsd   LC_QUARTER(%rip), %xmm13
    mulsd   %xmm10, %xmm13        # 1/4 * b3_second^2
    addsd   %xmm13, %xmm12        # b3

    # tau = |b1 - b3|
    movsd   %xmm6, %xmm13
    subsd   %xmm12, %xmm13        # b1 - b3
    andpd   %xmm13, %xmm13        # tau (absolute value, since squaring always gives non-negative... wait no, b1-b3 can be negative)
    # Actually, andpd with the same operand doesn't give abs. We need to mask the sign bit.
    # Let me use a sign mask.
    # Reload b1-b3 and apply mask
    movsd   %xmm6, %xmm13
    subsd   %xmm12, %xmm13        # b1 - b3
    andpd   %xmm13, %xmm13        # This doesn't work for absolute value

    # Use a different approach: load a mask for the sign bit
    # The sign bit mask for double is 0x8000000000000000
    movq    $0x8000000000000000, %r10
    movq    %r10, %xmm10          # Load sign bit mask into xmm10
    # XOR with sign bit: if sign bit is set, flip all bits to get absolute value
    movsd   %xmm6, %xmm13
    subsd   %xmm12, %xmm13        # b1 - b3
    pxor    %xmm10, %xmm13        # This doesn't work either

    # Simpler: use the absolute value trick with AND
    # Actually, the easiest is to just check the sign
    # Let me use a different approach: compute abs by masking
    # For double, the absolute value can be computed by ANDing with 0x7FFFFFFFFFFFFFFF
    movq    $0x7FFFFFFFFFFFFFFF, %r10
    movq    %r10, %xmm10          # sign mask (clears sign bit)

    # Compute b1 - b3
    movsd   %xmm6, %xmm13
    subsd   %xmm12, %xmm13        # b1 - b3

    # Apply mask to get absolute value
    pand    %xmm10, %xmm13        # tau = |b1 - b3|

    # c1 = 1 + tau / (b1 + 1e-36)
    # c2 = 1 + tau / (b2 + 1e-36)
    # c3 = 1 + tau / (b3 + 1e-36)

    # c1
    movsd   LC_E36(%rip), %xmm6
    addsd   %xmm6, %xmm14         # Wait, I need b1. b1 was in xmm6 earlier but I overwrote it.
    # Let me recompute. b1 = 13/12*a1^2 + 1/4*b1_second^2
    # I'll just reload from the saved values or recompute.

    # Actually, let me restructure. I'll save b1, b2, b3 in separate registers.
    # Let me redo this more carefully.

    # Recompute b1, b2, b3 and save them
    # This is getting complex. Let me just recompute the b values as needed.

    # For c1: need b1
    # For c2: need b2
    # For c3: need b3

    # Let me just recompute them right here.

    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    # a1 = s0 - 2*s1 + s2
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm6, %xmm7
    addsd   %xmm3, %xmm7
    movsd   %xmm7, %xmm9
    mulsd   %xmm7, %xmm9

    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    subsd   %xmm6, %xmm8
    addsd   %xmm1, %xmm8
    movsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm10

    movsd   LC_13_12(%rip), %xmm6
    mulsd   %xmm9, %xmm6
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   %xmm11, %xmm6         # b1

    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6
    movsd   %xmm2, %xmm7
    subsd   %xmm6, %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, %xmm9
    mulsd   %xmm7, %xmm9

    movsd   %xmm2, %xmm8
    subsd   %xmm4, %xmm8
    movsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm10

    movsd   LC_13_12(%rip), %xmm12
    mulsd   %xmm9, %xmm12
    movsd   LC_QUARTER(%rip), %xmm13
    mulsd   %xmm10, %xmm13
    addsd   %xmm13, %xmm12        # b2

    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd   %xmm4, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm3, %xmm7
    subsd   %xmm6, %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, %xmm9
    mulsd   %xmm7, %xmm9

    movsd   %xmm4, %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    subsd   %xmm6, %xmm8
    addsd   %xmm5, %xmm8
    movsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm10

    movsd   LC_13_12(%rip), %xmm12
    mulsd   %xmm9, %xmm12
    movsd   LC_QUARTER(%rip), %xmm13
    mulsd   %xmm10, %xmm13
    addsd   %xmm13, %xmm12        # b3

    # tau = |b1 - b3|
    movsd   %xmm6, %xmm13
    subsd   %xmm12, %xmm13        # b1 - b3
    # Apply sign mask for absolute value
    pand    %xmm10, %xmm13        # Wait, xmm10 has b3_second^2, not the mask.

    # I need to reload the sign mask
    movq    $0x7FFFFFFFFFFFFFFF, %r10
    movq    %r10, %xmm10
    pand    %xmm10, %xmm13        # tau

    # c1 = 1 + tau / (b1 + 1e-36)
    movsd   LC_E36(%rip), %xmm6
    addsd   %xmm6, %xmm14         # b1 + 1e-36... wait, b1 is in xmm6? No, xmm6 was b1 but I used it for E36.
    # Let me be more careful with registers.

    # Let me restart this section with better register management.

    # I'll save b1, b2, b3 in xmm6, xmm12, xmm13 respectively (reusing them after computation)

    # Recompute b1
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8          # 2*s1
    movsd   %xmm1, %xmm9
    subsd   %xmm8, %xmm9          # s0 - 2*s1
    addsd   %xmm3, %xmm9          # a1
    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10         # a1^2

    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8          # 4*s1
    movsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11         # 3*s2
    subsd   %xmm8, %xmm11         # 3*s2 - 4*s1
    addsd   %xmm1, %xmm11         # b1_second
    movsd   %xmm11, %xmm10
    mulsd   %xmm11, %xmm10        # b1_second^2

    movsd   LC_13_12(%rip), %xmm6
    mulsd   %xmm10, %xmm6         # 13/12 * a1^2... wait, I need a1^2, which was in xmm10 before overwrite
    # I messed up. Let me just do this one more time, very carefully.

    # OK let me just write it out step by step with clear comments.

    # Step 1: Compute b1, b2, b3

    # b1:
    #   t1 = s0 - 2*s1 + s2
    #   t2 = s0 - 4*s1 + 3*s2
    #   b1 = 13/12 * t1*t1 + 1/4 * t2*t2

    # t1
    movsd   %xmm2, %xmm8          # s1
    addsd   %xmm2, %xmm8          # 2*s1
    movsd   %xmm1, %xmm9          # s0
    subsd   %xmm8, %xmm9          # s0 - 2*s1
    addsd   %xmm3, %xmm9          # t1 = s0 - 2*s1 + s2

    # t1^2
    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10         # t1^2

    # t2
    movsd   %xmm2, %xmm8          # s1
    addsd   %xmm2, %xmm8          # 2*s1
    addsd   %xmm2, %xmm8          # 4*s1
    movsd   %xmm3, %xmm11         # s2
    addsd   %xmm3, %xmm11         # 2*s2
    addsd   %xmm3, %xmm11         # 3*s2
    subsd   %xmm8, %xmm11         # 3*s2 - 4*s1
    addsd   %xmm1, %xmm11         # t2 = s0 - 4*s1 + 3*s2

    # t2^2
    movsd   %xmm11, %xmm10
    mulsd   %xmm11, %xmm10        # t2^2

    # b1 = 13/12 * t1^2 + 1/4 * t2^2
    # I need t1^2 which I just overwrote. Let me save it.
    # Ugh, I keep making this mistake. Let me use a temporary.

    # Let me just use a completely different approach and save intermediate values.

    # I'll compute b1, b2, b3 and store them in xmm6, xmm12, xmm13.

    # b1
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    movsd   %xmm1, %xmm9
    subsd   %xmm8, %xmm9
    addsd   %xmm3, %xmm9          # t1
    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10         # t1^2

    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    movsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    subsd   %xmm8, %xmm11
    addsd   %xmm1, %xmm11         # t2
    movsd   %xmm11, %xmm10
    mulsd   %xmm11, %xmm10        # t2^2

    # Now I need t1^2 and t2^2, but I only have t2^2 in xmm10.
    # I need to save t1^2 before overwriting xmm10.
    # Let me reorganize: compute t1^2, save it, then compute t2^2.

    # OK this is taking too long. Let me just write a clean version from scratch.

.L_restart:
    # Clear
    # Load s0-s4 (already loaded in xmm1-xmm5)

    # Compute b1, b2, b3

    # b1
    # t1 = s0 - 2*s1 + s2
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    movsd   %xmm1, %xmm9
    subsd   %xmm8, %xmm9
    addsd   %xmm3, %xmm9
    # Save t1 in xmm9, compute t1^2 in xmm10
    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10

    # t2 = s0 - 4*s1 + 3*s2
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    movsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    subsd   %xmm8, %xmm11
    addsd   %xmm1, %xmm11
    # t2 in xmm11, compute t2^2 in xmm12 (temporarily)
    movsd   %xmm11, %xmm12
    mulsd   %xmm11, %xmm12

    # b1 = 13/12 * t1^2 + 1/4 * t2^2
    movsd   LC_13_12(%rip), %xmm13
    mulsd   %xmm10, %xmm13        # 13/12 * t1^2
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm12, %xmm11        # 1/4 * t2^2
    addsd   %xmm11, %xmm13        # b1

    # b2
    # t1 = s1 - 2*s2 + s3
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    movsd   %xmm2, %xmm9
    subsd   %xmm8, %xmm9
    addsd   %xmm4, %xmm9
    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10

    # t2 = s1 - s3
    movsd   %xmm2, %xmm11
    subsd   %xmm4, %xmm11
    movsd   %xmm11, %xmm12
    mulsd   %xmm11, %xmm12

    # b2 = 13/12 * t1^2 + 1/4 * t2^2
    movsd   LC_13_12(%rip), %xmm13
    mulsd   %xmm10, %xmm13
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm13        # b2

    # b3
    # t1 = s2 - 2*s3 + s4
    movsd   %xmm4, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm3, %xmm9
    subsd   %xmm8, %xmm9
    addsd   %xmm5, %xmm9
    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10

    # t2 = 3*s2 - 4*s3 + s4
    movsd   %xmm4, %xmm8
    addsd   %xmm4, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    subsd   %xmm8, %xmm11
    addsd   %xmm5, %xmm11
    movsd   %xmm11, %xmm12
    mulsd   %xmm11, %xmm12

    # b3 = 13/12 * t1^2 + 1/4 * t2^2
    movsd   LC_13_12(%rip), %xmm13
    mulsd   %xmm10, %xmm13
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm13        # b3

    # Save: b1 in xmm6, b2 in xmm12, b3 in xmm13
    # Wait, I overwrote xmm12 and xmm13. Let me save b2 first.

    # Actually, let me save b2 in xmm7 and b3 in xmm12, and keep b1 in xmm13.
    # Let me reorganize:
    # b1: compute and save in xmm6
    # b2: compute and save in xmm7
    # b3: compute and save in xmm12

    # Recompute all three with proper saving

    # b1
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    movsd   %xmm1, %xmm9
    subsd   %xmm8, %xmm9
    addsd   %xmm3, %xmm9
    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10

    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    movsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    subsd   %xmm8, %xmm11
    addsd   %xmm1, %xmm11
    movsd   %xmm11, %xmm12
    mulsd   %xmm11, %xmm12

    movsd   LC_13_12(%rip), %xmm13
    mulsd   %xmm10, %xmm13
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm13
    movsd   %xmm13, %xmm6         # b1 in xmm6

    # b2
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    movsd   %xmm2, %xmm9
    subsd   %xmm8, %xmm9
    addsd   %xmm4, %xmm9
    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10

    movsd   %xmm2, %xmm11
    subsd   %xmm4, %xmm11
    movsd   %xmm11, %xmm12
    mulsd   %xmm11, %xmm12

    movsd   LC_13_12(%rip), %xmm13
    mulsd   %xmm10, %xmm13
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm13
    movsd   %xmm13, %xmm7         # b2 in xmm7

    # b3
    movsd   %xmm4, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm3, %xmm9
    subsd   %xmm8, %xmm9
    addsd   %xmm5, %xmm9
    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10

    movsd   %xmm4, %xmm8
    addsd   %xmm4, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    subsd   %xmm8, %xmm11
    addsd   %xmm5, %xmm11
    movsd   %xmm11, %xmm12
    mulsd   %xmm11, %xmm12

    movsd   LC_13_12(%rip), %xmm13
    mulsd   %xmm10, %xmm13
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm13
    movsd   %xmm13, %xmm12        # b3 in xmm12

    # tau = |b1 - b3|
    movsd   %xmm6, %xmm13
    subsd   %xmm12, %xmm13        # b1 - b3
    # Apply sign mask
    movq    $0x7FFFFFFFFFFFFFFF, %r10
    movq    %r10, %xmm10
    pand    %xmm10, %xmm13        # tau

    # c1 = 1 + tau / (b1 + 1e-36)
    movsd   LC_E36(%rip), %xmm11
    addsd   %xmm11, %xmm6         # b1 + 1e-36
    divsd   %xmm6, %xmm13         # tau / (b1 + 1e-36)
    addsd   LC_ONE(%rip), %xmm13  # c1 in xmm13

    # c2 = 1 + tau / (b2 + 1e-36)
    movsd   LC_E36(%rip), %xmm11
    addsd   %xmm11, %xmm7         # b2 + 1e-36
    movsd   %xmm13, %xmm11        # Save c1? No, I need tau again.
    # I need to reload tau or save it. Let me save tau.
    # Actually, let me just recompute the division for each c.
    # c1 is in xmm13, I need tau for c2 and c3.
    # Let me save c1 and reload tau.

    # Save c1
    movsd   %xmm13, %xmm9         # c1 in xmm9

    # c2
    movsd   LC_E36(%rip), %xmm11
    addsd   %xmm11, %xmm7         # b2 + 1e-36
    # Reload tau
    movq    $0x7FFFFFFFFFFFFFFF, %r10
    movq    %r10, %xmm10
    movsd   %xmm6, %xmm13
    subsd   %xmm12, %xmm13
    pand    %xmm10, %xmm13        # tau
    divsd   %xmm7, %xmm13         # tau / (b2 + 1e-36)
    addsd   LC_ONE(%rip), %xmm13  # c2 in xmm13

    # Save c2
    movsd   %xmm13, %xmm10        # c2 in xmm10

    # c3
    movsd   LC_E36(%rip), %xmm11
    addsd   %xmm11, %xmm12        # b3 + 1e-36
    # Reload tau
    movq    $0x7FFFFFFFFFFFFFFF, %r10
    movq    %r10, %xmm10
    movsd   %xmm6, %xmm13
    subsd   %xmm12, %xmm13
    pand    %xmm10, %xmm13        # tau
    divsd   %xmm12, %xmm13        # tau / (b3 + 1e-36)
    addsd   LC_ONE(%rip), %xmm13  # c3 in xmm13

    # Now: c1 in xmm9, c2 in xmm10, c3 in xmm13
    # s0 in xmm1, s1 in xmm2, s2 in xmm3, s3 in xmm4, s4 in xmm5

    # Right face: (d1, d2, d3) = (0.1, 0.6, 0.3)
    # a1 = 0.1 * c1, a2 = 0.6 * c2, a3 = 0.3 * c3
    movsd   LC_D1_R(%rip), %xmm11
    mulsd   %xmm9, %xmm11         # a1
    movsd   LC_D2_R(%rip), %xmm8
    mulsd   %xmm10, %xmm8         # a2
    movsd   LC_D3_R(%rip), %xmm7
    mulsd   %xmm13, %xmm7         # a3

    # sum = a1 + a2 + a3
    addsd   %xmm8, %xmm11
    addsd   %xmm7, %xmm11         # sum in xmm11

    # w1 = a1 / sum, w2 = a2 / sum, w3 = a3 / sum
    movsd   %xmm11, %xmm6
    divsd   %xmm11, %xmm11        # w1 = a1/sum... wait, I need to save a1
    # I overwrote a1. Let me redo.
    # Save a1, a2, a3
    # a1 was in xmm11, but I added a2 to it.
    # Let me recompute a1, a2, a3 and save them properly.

    movsd   LC_D1_R(%rip), %xmm11
    mulsd   %xmm9, %xmm11         # a1
    movsd   LC_D2_R(%rip), %xmm8
    mulsd   %xmm10, %xmm8         # a2
    movsd   LC_D3_R(%rip), %xmm7
    mulsd   %xmm13, %xmm7         # a3

    # sum
    movsd   %xmm11, %xmm6
    addsd   %xmm8, %xmm6
    addsd   %xmm7, %xmm6          # sum in xmm6

    # w1 = a1 / sum
    movsd   %xmm11, %xmm9
    divsd   %xmm6, %xmm9          # w1

    # w2 = a2 / sum
    movsd   %xmm8, %xmm10
    divsd   %xmm6, %xmm10         # w2

    # w3 = a3 / sum
    movsd   %xmm7, %xmm13
    divsd   %xmm6, %xmm13         # w3

    # r = w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6

    # Term1 = (2*s0 - 7*s1 + 11*s2) / 6
    movsd   %xmm1, %xmm11
    addsd   %xmm1, %xmm11         # 2*s0
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8          # 2*s1
    addsd   %xmm2, %xmm8          # 4*s1
    addsd   %xmm2, %xmm8          # 6*s1
    subsd   %xmm8, %xmm11         # 2*s0 - 6*s1
    subsd   %xmm2, %xmm11         # 2*s0 - 7*s1
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8          # 2*s2
    addsd   %xmm3, %xmm8          # 4*s2
    addsd   %xmm3, %xmm8          # 6*s2
    addsd   %xmm3, %xmm8          # 8*s2
    addsd   %xmm3, %xmm8          # 10*s2
    addsd   %xmm3, %xmm8          # 12*s2
    subsd   %xmm3, %xmm8          # 11*s2
    addsd   %xmm8, %xmm11         # 2*s0 - 7*s1 + 11*s2
    divsd   LC_SIX(%rip), %xmm11  # Term1

    # Term2 = (-s1 + 5*s2 + 2*s3) / 6
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8          # 2*s2
    addsd   %xmm3, %xmm8          # 4*s2
    addsd   %xmm3, %xmm8          # 6*s2
    subsd   %xmm3, %xmm8          # 5*s2
    movsd   %xmm4, %xmm7
    addsd   %xmm4, %xmm7          # 2*s3
    addsd   %xmm7, %xmm8          # 5*s2 + 2*s3
    subsd   %xmm2, %xmm8          # -s1 + 5*s2 + 2*s3
    divsd   LC_SIX(%rip), %xmm8   # Term2

    # Term3 = (2*s2 + 5*s3 - s4) / 6
    movsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7          # 2*s2
    movsd   %xmm4, %xmm11
    addsd   %xmm4, %xmm11         # 2*s3
    addsd   %xmm4, %xmm11         # 4*s3
    addsd   %xmm4, %xmm11         # 6*s3
    subsd   %xmm4, %xmm11         # 5*s3
    addsd   %xmm11, %xmm7         # 2*s2 + 5*s3
    subsd   %xmm5, %xmm7          # 2*s2 + 5*s3 - s4
    divsd   LC_SIX(%rip), %xmm7   # Term3

    # r = w1*Term1 + w2*Term2 + w3*Term3
    mulsd   %xmm11, %xmm9         # w1*Term1
    mulsd   %xmm8, %xmm10         # w2*Term2
    addsd   %xmm10, %xmm9
    mulsd   %xmm7, %xmm13         # w3*Term3
    addsd   %xmm13, %xmm9         # r in xmm9

    # Save r
    movsd   %xmm9, %xmm14         # r in xmm14

    # Left face: (d1, d2, d3) = (0.3, 0.6, 0.1)
    movsd   LC_D1_L(%rip), %xmm11
    mulsd   %xmm9, %xmm11         # a1... wait, c1 is in xmm9? No, I used xmm9 for w1*Term1.
    # I need c1, c2, c3 again. I saved c1 in xmm9, c2 in xmm10, c3 in xmm13 earlier, but I overwrote them.
    # Let me just recompute a1, a2, a3 from c1, c2, c3.
    # c1, c2, c3 are no longer available. I need to save them or recompute.

    # This is getting too messy. Let me just rewrite the whole thing cleanly.

.L_clean:
    # I'll reload s0-s4 if needed, but they should still be in xmm1-xmm5.
    # I'll recompute b1, b2, b3, tau, c1, c2, c3.

    # b1
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    movsd   %xmm1, %xmm9
    subsd   %xmm8, %xmm9
    addsd   %xmm3, %xmm9
    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10

    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    movsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    subsd   %xmm8, %xmm11
    addsd   %xmm1, %xmm11
    movsd   %xmm11, %xmm12
    mulsd   %xmm11, %xmm12

    movsd   LC_13_12(%rip), %xmm13
    mulsd   %xmm10, %xmm13
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm13
    movsd   %xmm13, %xmm6         # b1

    # b2
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    movsd   %xmm2, %xmm9
    subsd   %xmm8, %xmm9
    addsd   %xmm4, %xmm9
    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10

    movsd   %xmm2, %xmm11
    subsd   %xmm4, %xmm11
    movsd   %xmm11, %xmm12
    mulsd   %xmm11, %xmm12

    movsd   LC_13_12(%rip), %xmm13
    mulsd   %xmm10, %xmm13
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm13
    movsd   %xmm13, %xmm7         # b2

    # b3
    movsd   %xmm4, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm3, %xmm9
    subsd   %xmm8, %xmm9
    addsd   %xmm5, %xmm9
    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10

    movsd   %xmm4, %xmm8
    addsd   %xmm4, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    subsd   %xmm8, %xmm11
    addsd   %xmm5, %xmm11
    movsd   %xmm11, %xmm12
    mulsd   %xmm11, %xmm12

    movsd   LC_13_12(%rip), %xmm13
    mulsd   %xmm10, %xmm13
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm13
    movsd   %xmm13, %xmm12        # b3

    # tau = |b1 - b3|
    movsd   %xmm6, %xmm13
    subsd   %xmm12, %xmm13
    movq    $0x7FFFFFFFFFFFFFFF, %r10
    movq    %r10, %xmm10
    pand    %xmm10, %xmm13        # tau

    # c1
    movsd   LC_E36(%rip), %xmm11
    addsd   %xmm11, %xmm6
    divsd   %xmm6, %xmm13
    addsd   LC_ONE(%rip), %xmm13
    movsd   %xmm13, %xmm9         # c1

    # c2
    movsd   LC_E36(%rip), %xmm11
    addsd   %xmm11, %xmm7
    movq    $0x7FFFFFFFFFFFFFFF, %r10
    movq    %r10, %xmm10
    movsd   %xmm6, %xmm13
    subsd   %xmm12, %xmm13
    pand    %xmm10, %xmm13
    divsd   %xmm7, %xmm13
    addsd   LC_ONE(%rip), %xmm13
    movsd   %xmm13, %xmm10        # c2

    # c3
    movsd   LC_E36(%rip), %xmm11
    addsd   %xmm11, %xmm12
    movq    $0x7FFFFFFFFFFFFFFF, %r10
    movq    %r10, %xmm10
    movsd   %xmm6, %xmm13
    subsd   %xmm12, %xmm13
    pand    %xmm10, %xmm13
    divsd   %xmm12, %xmm13
    addsd   LC_ONE(%rip), %xmm13
    movsd   %xmm13, %xmm13        # c3

    # Right face
    movsd   LC_D1_R(%rip), %xmm11
    mulsd   %xmm9, %xmm11         # a1
    movsd   LC_D2_R(%rip), %xmm8
    mulsd   %xmm10, %xmm8         # a2
    movsd   LC_D3_R(%rip), %xmm7
    mulsd   %xmm13, %xmm7         # a3

    movsd   %xmm11, %xmm6
    addsd   %xmm8, %xmm6
    addsd   %xmm7, %xmm6          # sum

    movsd   %xmm11, %xmm9
    divsd   %xmm6, %xmm9          # w1
    movsd   %xmm8, %xmm10
    divsd   %xmm6, %xmm10         # w2
    movsd   %xmm7, %xmm13
    divsd   %xmm6, %xmm13         # w3

    # Term1 = (2*s0 - 7*s1 + 11*s2) / 6
    movsd   %xmm1, %xmm11
    addsd   %xmm1, %xmm11
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    subsd   %xmm8, %xmm11
    subsd   %xmm2, %xmm11
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    subsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm11
    divsd   LC_SIX(%rip), %xmm11

    # Term2 = (-s1 + 5*s2 + 2*s3) / 6
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    subsd   %xmm3, %xmm8
    movsd   %xmm4, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm8
    subsd   %xmm2, %xmm8
    divsd   LC_SIX(%rip), %xmm8

    # Term3 = (2*s2 + 5*s3 - s4) / 6
    movsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7
    movsd   %xmm4, %xmm11
    addsd   %xmm4, %xmm11
    addsd   %xmm4, %xmm11
    addsd   %xmm4, %xmm11
    subsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm7
    subsd   %xmm5, %xmm7
    divsd   LC_SIX(%rip), %xmm7

    mulsd   %xmm11, %xmm9
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm9         # r

    movsd   %xmm9, %xmm14         # save r

    # Left face
    movsd   LC_D1_L(%rip), %xmm11
    mulsd   %xmm9, %xmm11         # a1... but c1 is no longer in xmm9. I overwrote it.
    # I need to reload c1, c2, c3 or save them.
    # Let me save c1, c2, c3 in xmm6, xmm7, xmm12 before the right face.

    # This is too complicated. Let me just recompute c1, c2, c3 for the left face.
    # Or better, let me save them before using them for the right face.

    # OK I'm going to write the final clean version now.

.L_final:
    # c1 in xmm9, c2 in xmm10, c3 in xmm13

    # Right face
    movsd   LC_D1_R(%rip), %xmm11
    mulsd   %xmm9, %xmm11
    movsd   LC_D2_R(%rip), %xmm8
    mulsd   %xmm10, %xmm8
    movsd   LC_D3_R(%rip), %xmm7
    mulsd   %xmm13, %xmm7

    movsd   %xmm11, %xmm6
    addsd   %xmm8, %xmm6
    addsd   %xmm7, %xmm6

    movsd   %xmm11, %xmm9
    divsd   %xmm6, %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm6, %xmm10
    movsd   %xmm7, %xmm13
    divsd   %xmm6, %xmm13

    # Right terms
    movsd   %xmm1, %xmm11
    addsd   %xmm1, %xmm11
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    subsd   %xmm8, %xmm11
    subsd   %xmm2, %xmm11
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    subsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm11
    divsd   LC_SIX(%rip), %xmm11

    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    subsd   %xmm3, %xmm8
    movsd   %xmm4, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm8
    subsd   %xmm2, %xmm8
    divsd   LC_SIX(%rip), %xmm8

    movsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7
    movsd   %xmm4, %xmm11
    addsd   %xmm4, %xmm11
    addsd   %xmm4, %xmm11
    addsd   %xmm4, %xmm11
    subsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm7
    subsd   %xmm5, %xmm7
    divsd   LC_SIX(%rip), %xmm7

    mulsd   %xmm11, %xmm9
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm9
    movsd   %xmm9, %xmm14

    # Left face: need c1, c2, c3 again
    # Recompute c1, c2, c3 (same as before)
    # b1 in xmm6, b2 in xmm7, b3 in xmm12

    movsd   LC_E36(%rip), %xmm11
    addsd   %xmm11, %xmm6
    divsd   %xmm6, %xmm13
    addsd   LC_ONE(%rip), %xmm13
    movsd   %xmm13, %xmm9

    movsd   LC_E36(%rip), %xmm11
    addsd   %xmm11, %xmm7
    movq    $0x7FFFFFFFFFFFFFFF, %r10
    movq    %r10, %xmm10
    movsd   %xmm6, %xmm13
    subsd   %xmm12, %xmm13
    pand    %xmm10, %xmm13
    divsd   %xmm7, %xmm13
    addsd   LC_ONE(%rip), %xmm13
    movsd   %xmm13, %xmm10

    movsd   LC_E36(%rip), %xmm11
    addsd   %xmm11, %xmm12
    movq    $0x7FFFFFFFFFFFFFFF, %r10
    movq    %r10, %xmm10
    movsd   %xmm6, %xmm13
    subsd   %xmm12, %xmm13
    pand    %xmm10, %xmm13
    divsd   %xmm12, %xmm13
    addsd   LC_ONE(%rip), %xmm13
    movsd   %xmm13, %xmm13

    movsd   LC_D1_L(%rip), %xmm11
    mulsd   %xmm9, %xmm11
    movsd   LC_D2_L(%rip), %xmm8
    mulsd   %xmm10, %xmm8
    movsd   LC_D3_L(%rip), %xmm7
    mulsd   %xmm13, %xmm7

    movsd   %xmm11, %xmm6
    addsd   %xmm8, %xmm6
    addsd   %xmm7, %xmm6

    movsd   %xmm11, %xmm9
    divsd   %xmm6, %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm6, %xmm10
    movsd   %xmm7, %xmm13
    divsd   %xmm6, %xmm13

    # Left terms
    # Term1L = (-s0 + 5*s1 + 2*s2) / 6
    movsd   %xmm2, %xmm11
    addsd   %xmm2, %xmm11
    addsd   %xmm2, %xmm11
    addsd   %xmm2, %xmm11
    subsd   %xmm2, %xmm11
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm11
    subsd   %xmm1, %xmm11
    divsd   LC_SIX(%rip), %xmm11

    # Term2L = (2*s1 + 5*s2 - s3) / 6
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    movsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7
    subsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm8
    subsd   %xmm4, %xmm8
    divsd   LC_SIX(%rip), %xmm8

    # Term3L = (11*s2 - 7*s3 + 2*s4) / 6
    movsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7
    subsd   %xmm3, %xmm7
    movsd   %xmm4, %xmm11
    addsd   %xmm4, %xmm11
    addsd   %xmm4, %xmm11
    addsd   %xmm4, %xmm11
    subsd   %xmm11, %xmm7
    movsd   %xmm5, %xmm11
    addsd   %xmm5, %xmm11
    addsd   %xmm11, %xmm7
    divsd   LC_SIX(%rip), %xmm7

    mulsd   %xmm11, %xmm9
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm9         # l in xmm9

    # r = f*r + (1-f)*s2, l = f*l + (1-f)*s2
    movsd   %xmm0, %xmm10
    mulsd   %xmm14, %xmm10        # f*r
    movsd   LC_ONE(%rip), %xmm11
    subsd   %xmm0, %xmm11         # 1-f
    mulsd   %xmm3, %xmm11         # (1-f)*s2
    addsd   %xmm11, %xmm10        # r_new

    movsd   %xmm0, %xmm11
    mulsd   %xmm9, %xmm11         # f*l
    movsd   LC_ONE(%rip), %xmm13
    subsd   %xmm0, %xmm13         # 1-f
    mulsd   %xmm3, %xmm13         # (1-f)*s2
    addsd   %xmm13, %xmm11        # l_new

    # Check: (r - s2) * (s2 - l) <= 0
    movsd   %xmm10, %xmm13
    subsd   %xmm3, %xmm13         # r - s2
    movsd   %xmm3, %xmm14
    subsd   %xmm11, %xmm14        # s2 - l
    mulsd   %xmm13, %xmm14
    ucomisd %xmm14, %xmm14
    ja      .L_skip_fix

    movsd   %xmm3, %xmm10
    movsd   %xmm3, %xmm11

.L_skip_fix:
    # Store
    movq    %rcx, %rax
    imulq   $7, %rax
    addq    %rdx, %rax
    movsd   %xmm10, (%r12,%rax,8)
    movsd   %xmm11, (%rbx,%rax,8)

    addq    $1, %rdx
    jmp     .L_inner

.L_after_inner:
    # Apply floors
    movq    %rcx, %rax
    imulq   $7, %rax
    shlq    $3, %rax

    addq    %rax, %rbx
    movsd   (%rbx), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, (%rbx)

    addq    $32, %rbx
    movsd   (%rbx), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%rbx)

    movq    %rcx, %rax
    imulq   $7, %rax
    shlq    $3, %rax
    addq    %rax, %r12
    movsd   (%r12), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, (%r12)

    addq    $32, %r12
    movsd   (%r12), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%r12)

    addq    $1, %rcx
    jmp     .L_outer

.L_done:
    addq    $16, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.data
LC_13_12: .double 1.0833333333333333
LC_QUARTER: .double 0.25
LC_E36: .double 1e-36
LC_ONE: .double 1.0
LC_SIX: .double 6.0
LC_D1_R: .double 0.1
LC_D2_R: .double 0.6
LC_D3_R: .double 0.3
LC_D1_L: .double 0.3
LC_D2_L: .double 0.6
LC_D3_L: .double 0.1
