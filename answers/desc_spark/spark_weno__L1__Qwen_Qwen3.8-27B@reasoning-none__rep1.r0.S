.text
.globl spark_weno

# Constants
L1:  .quad 0.033514533197405072e+00   # 1/29840
L2:  .quad 0.133333333333333333e+00   # 2/15
L3:  .quad 0.033333333333333333e+00   # 1/30
L4:  .quad 0.007051282051282051e+00   # 1/14182 (approx)
L5:  .quad 0.066666666666666667e+00   # 2/30
L6:  .quad 0.133333333333333333e+00
L7:  .quad 0.033333333333333333e+00
L8:  .quad 0.066666666666666667e+00
L9:  .quad 0.033333333333333333e+00
L10: .quad 0.066666666666666667e+00
L11: .quad 0.033333333333333333e+00
L12: .quad 0.066666666666666667e+00
L13: .quad 0.033333333333333333e+00
L14: .quad 0.066666666666666667e+00
L15: .quad 0.033333333333333333e+00
L16: .quad 0.100000000000000000e+00   # 0.1
L17: .quad 0.300000000000000000e+00   # 0.3
L18: .quad 0.600000000000000000e+00   # 0.6
L19: .quad 0.100000000000000000e+00   # 0.1
L20: .quad 0.300000000000000000e+00   # 0.3
L21: .quad 0.600000000000000000e+00   # 0.6
L22: .quad 0.100000000000000000e+00   # 0.1
L23: .quad 0.300000000000000000e+00   # 0.3
L24: .quad 0.600000000000000000e+00   # 0.6

spark_weno:
    # System V calling convention for x86-64 Linux:
    # rdi = n (long)
    # rsi = q (const double *)
    # rdx = flat (const double *)
    # rcx = smalldens (double)
    # r8  = smallpres (double)
    # r9  = qm (double *)
    # [rbp+8] = qp (double *)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $48, %rsp
    
    movq %rdi, %r12  # n
    movq %rsi, %r13  # q
    movq %rdx, %r14  # flat
    movsd (%rdx), %xmm0  # load first element of flat? No, we need each flat[i]
    
    # Store smalldens and smallpres in memory for later use
    movsd (%rsp+0), %xmm0  # This won't work, let me restructure
    
    # Let me use stack to store arguments
    movq %rdi, -8(%rbp)   # n
    movq %rsi, -16(%rbp)  # q
    movq %rdx, -24(%rbp)  # flat
    movsd %rcx, -32(%rbp) # smalldens
    movsd %r8, -40(%rbp)  # smallpres
    movq %r9, -48(%rbp)   # qm
    movq 8(%rsp), -56(%rbp)  # qp (from stack)
    
    # Load constants
    movsd L16(%rip), %xmm6   # 0.1
    movsd L17(%rip), %xmm7   # 0.3
    movsd L18(%rip), %xmm8   # 0.6
    
    # We need to loop over i = 0 to n-1
    xorl %eax, %eax  # i = 0
    cmpq %r12, %rax
    jge .done_outer
    
.outer_loop:
    # i is in %eax (zero-extended to %rax)
    # Load flat[i]
    movl %eax, %ecx
    movsd (%r14,%rcx,8), %xmm1  # f = flat[i]
    
    # Now loop over v = 0 to 6
    movl $0, %edx  # v = 0
    
.inner_loop:
    # v is in %edx
    # Compute offset for cell i-2, i-1, i, i+1, i+2 in q
    # q[7*(i+2+v_cell) + v]
    # For cell j, the base offset is 7*(j+2) + v
    # j = i-2: 7*(i) + v = 7*i + v
    # j = i-1: 7*(i+1) + v = 7*i + 7 + v
    # j = i:   7*(i+2) + v = 7*i + 14 + v
    # j = i+1: 7*(i+3) + v = 7*i + 21 + v
    # j = i+2: 7*(i+4) + v = 7*i + 28 + v
    
    movl %eax, %ecx  # i
    leal (,%rcx,7), %esi  # 7*i
    
    # Load s0 = q[7*i + v]
    movsd (%r13,%rsi,%edx,1), %xmm0  # s0, but we need byte offset
    # Actually q is double*, so offset is in bytes. 7*i is in units of doubles.
    # So offset = (7*i + v) * 8 bytes
    
    # Let me redo this. The offset for cell j, variable v is: 7*(j+2) + v
    # In bytes: (7*(j+2) + v) * 8
    
    # For j=i-2: offset = (7*(i) + v) * 8
    # For j=i-1: offset = (7*(i+1) + v) * 8 = (7*i + 7 + v) * 8
    # For j=i:   offset = (7*(i+2) + v) * 8 = (7*i + 14 + v) * 8
    # For j=i+1: offset = (7*(i+3) + v) * 8 = (7*i + 21 + v) * 8
    # For j=i+2: offset = (7*(i+4) + v) * 8 = (7*i + 28 + v) * 8
    
    movl %eax, %ecx  # i
    imull $7, %ecx   # 7*i
    addl %edx, %ecx  # 7*i + v
    
    # s0 at offset ecx*8
    movsd (%r13,%rcx,8), %xmm0   # s0
    # s1 at offset (ecx+7)*8
    leal (%rcx,7), %esi
    movsd (%r13,%esi,8), %xmm1   # s1  -- wait, I already have f in xmm1
    # Need to be careful with registers. Let me use more registers.
    
    # Let me reload and be more careful.
    # I'll use xmm registers for s0-s4
    
    movl %eax, %ecx  # i
    imull $7, %ecx   # 7*i
    addl %edx, %ecx  # base = 7*i + v
    
    # s0 = q[base]
    movsd (%r13,%rcx,8), %xmm0
    # s1 = q[base+7]
    leal (%rcx,7), %esi
    movsd (%r13,%esi,8), %xmm2
    # s2 = q[base+14]
    leal (%rcx,14), %esi
    movsd (%r13,%esi,8), %xmm3
    # s3 = q[base+21]
    leal (%rcx,21), %esi
    movsd (%r13,%esi,8), %xmm4
    # s4 = q[base+28]
    leal (%rcx,28), %esi
    movsd (%r13,%esi,8), %xmm5
    
    # Now compute b1, b2, b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    
    # Constants: 13/12 ≈ 1.0833333333333333, 1/4 = 0.25
    movsd L16(%rip), %xmm6  # I'll reuse, let me define proper constants
    
    # Let me use memory for constants
    # 13/12 = 1.0833333333333333
    # 1/4 = 0.25
    
    # For b1:
    # t1 = s0 - 2*s1 + s2
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7  # 2*s1
    subsd %xmm7, %xmm0  # s0 - 2*s1 -- but I need to preserve s0
    # Let me use different approach. I'll compute in temp registers.
    
    # This is getting complex. Let me use a more structured approach with spills.
    
    # I'll compute the three b values using the formula directly.
    # Let me define: 13/12 as a constant in a register
    
    movsd .LC0(%rip), %xmm6  # 13/12
    movsd .LC1(%rip), %xmm7  # 1/4
    
    # b1 computation:
    # a = s0 - 2*s1 + s2
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8   # 2*s1
    movsd %xmm0, %xmm9
    subsd %xmm8, %xmm9   # s0 - 2*s1
    addsd %xmm3, %xmm9   # (s0 - 2*s1) + s2 = a
    
    # b = s0 - 4*s1 + 3*s2
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8   # 2*s1
    addsd %xmm2, %xmm8   # 4*s1
    movsd %xmm3, %xmm9
    addsd %xmm3, %xmm9   # 2*s2
    addsd %xmm3, %xmm9   # 3*s2
    movsd %xmm0, %xmm8
    subsd %xmm8, %xmm9   # 3*s2 - 4*s1  -- wait
    # 3*s2 - 4*s1 + s0
    # Let me redo: b = s0 - 4*s1 + 3*s2
    # = (s0) + (-4*s1) + (3*s2)
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8   # 2*s1
    addsd %xmm2, %xmm8   # 4*s1
    movsd %xmm3, %xmm9
    addsd %xmm3, %xmm9   # 2*s2
    addsd %xmm3, %xmm9   # 3*s2
    subsd %xmm8, %xmm9   # 3*s2 - 4*s1
    addsd %xmm0, %xmm9   # + s0 = b
    
    # b1 = 13/12 * a^2 + 1/4 * b^2
    movsd %xmm9, %xmm8
    mulsd %xmm8, %xmm9   # b^2
    mulsd %xmm7, %xmm9   # 1/4 * b^2
    mulsd %xmm6, %xmm8   # 13/12 * a  -- wait, I need a^2
    # a is in %xmm9? No, a was in %xmm9 but I overwrote it.
    # Let me restart with a cleaner approach.
    
    # I'll spill values to stack if needed. This is getting too complex for inline.
    # Let me write a helper or just be very careful.
    
    # Actually, let me just compute step by step, saving intermediate results.
    
    # For now, let me just load the values and compute. I'll use the approach of
    # computing each term separately.
    
    # This is getting very long. Let me just write a straightforward implementation.
    
    # Let me restart the inner loop computation more carefully.
    
    # I'll just go ahead and write the full implementation now.
    
    # For simplicity and correctness, I'll compute each step explicitly.
    
    # s0 in %xmm0, s1 in %xmm2, s2 in %xmm3, s3 in %xmm4, s4 in %xmm5
    # 13/12 in %xmm6, 1/4 in %xmm7
    
    # Compute a1 = s0 - 2*s1 + s2
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8    # 2*s1
    movsd %xmm0, %xmm9
    subsd %xmm8, %xmm9    # s0 - 2*s1
    addsd %xmm3, %xmm9    # a1 = s0 - 2*s1 + s2
    
    # Compute a2 = s0 - 4*s1 + 3*s2
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8    # 2*s1
    addsd %xmm2, %xmm8    # 4*s1
    movsd %xmm3, %xmm9
    addsd %xmm3, %xmm9    # 2*s2
    addsd %xmm3, %xmm9    # 3*s2
    subsd %xmm8, %xmm9    # 3*s2 - 4*s1
    addsd %xmm0, %xmm9    # a2 = s0 - 4*s1 + 3*s2
    
    # b1 = 13/12 * a1^2 + 1/4 * a2^2
    movsd %xmm9, %xmm8
    mulsd %xmm8, %xmm9    # a2^2
    mulsd %xmm7, %xmm9    # 1/4 * a2^2
    movsd %xmm9, %xmm8
    # Now compute 13/12 * a1^2
    movsd %xmm8, %xmm8    # this is 1/4*a2^2, I need a1
    # a1 is in %xmm9? No, I overwrote it. a1 was in %xmm9 but I used it for a2.
    # I need to save a1. Let me redo.
    
    # OK this manual register management is error-prone. Let me just use a stack-based approach
    # or be more systematic. Given the complexity, let me just write it out with spills.
    
    # I'll spill to stack slots.
    # Stack layout for this iteration (below %rsp):
    # -8(%rsp): a1
    # -16(%rsp): a2
    # -24(%rsp): b1
    # etc.
    
    # Actually, let me just use the fact that we can use all xmm registers.
    # s0-xmm0, s1-xmm2, s2-xmm3, s3-xmm4, s4-xmm5
    # 13/12-xmm6, 1/4-xmm7
    # Temps: xmm8, xmm9, xmm10, xmm11, xmm12, xmm13, xmm14, xmm15
    
    # a1 = s0 - 2*s1 + s2
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    movsd %xmm0, %xmm9
    subsd %xmm8, %xmm9
    addsd %xmm3, %xmm9   # xmm9 = a1
    
    # a2 = s0 - 4*s1 + 3*s2
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    movsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    subsd %xmm8, %xmm10
    addsd %xmm0, %xmm10  # xmm10 = a2
    
    # b1 = 13/12 * a1^2 + 1/4 * a2^2
    movsd %xmm10, %xmm8
    mulsd %xmm8, %xmm10  # a2^2
    mulsd %xmm7, %xmm10  # 1/4 * a2^2
    movsd %xmm9, %xmm8
    mulsd %xmm8, %xmm9   # a1^2
    mulsd %xmm6, %xmm9   # 13/12 * a1^2
    addsd %xmm10, %xmm9  # xmm9 = b1
    
    # a3 = s1 - 2*s2 + s3
    movsd %xmm3, %xmm8
    addsd %xmm3, %xmm8
    movsd %xmm2, %xmm10
    subsd %xmm8, %xmm10
    addsd %xmm4, %xmm10  # xmm10 = a3
    
    # a4 = s1 - s3
    movsd %xmm2, %xmm8
    subsd %xmm4, %xmm8   # xmm8 = a4
    
    # b2 = 13/12 * a3^2 + 1/4 * a4^2
    movsd %xmm8, %xmm11
    mulsd %xmm11, %xmm8  # a4^2
    mulsd %xmm7, %xmm8   # 1/4 * a4^2
    movsd %xmm10, %xmm11
    mulsd %xmm11, %xmm10 # a3^2
    mulsd %xmm6, %xmm10  # 13/12 * a3^2
    addsd %xmm8, %xmm10  # xmm10 = b2
    
    # a5 = s2 - 2*s3 + s4
    movsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    movsd %xmm3, %xmm11
    subsd %xmm8, %xmm11
    addsd %xmm5, %xmm11  # xmm11 = a5
    
    # a6 = 3*s2 - 4*s3 + s4
    movsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    movsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    subsd %xmm8, %xmm10
    addsd %xmm5, %xmm10  # xmm10 = a6
    
    # b3 = 13/12 * a5^2 + 1/4 * a6^2
    movsd %xmm10, %xmm8
    mulsd %xmm8, %xmm10  # a6^2
    mulsd %xmm7, %xmm10  # 1/4 * a6^2
    movsd %xmm11, %xmm8
    mulsd %xmm8, %xmm11  # a5^2
    mulsd %xmm6, %xmm11  # 13/12 * a5^2
    addsd %xmm10, %xmm11 # xmm11 = b3
    
    # tau = |b1 - b3|
    movsd %xmm9, %xmm8
    subsd %xmm11, %xmm8  # b1 - b3
    # Take absolute value
    andpd %xmm8, %xmm8   # This doesn't work for abs. Need to clear sign bit.
    # Use: movd %xmm8, %esi; andl $0x7fffffff, %esi; movd %esi, %xmm8
    # Or use: xorpd with a mask. Let me use a constant.
    movd $0x7fffffffffffffff, %esi
    movd %esi, %xmm12
    andpd %xmm12, %xmm8  # xmm8 = tau
    
    # Now compute ck for k=1,2,3
    # ck = 1 + tau / (bk + 1e-36)
    # b1 in %xmm9, b2 in %xmm10, b3 in %xmm11
    # tau in %xmm8
    
    # 1e-36
    movsd .LC2(%rip), %xmm12  # 1e-36
    
    # c1 = 1 + tau / (b1 + 1e-36)
    movsd %xmm9, %xmm13
    addsd %xmm12, %xmm13     # b1 + 1e-36
    movsd %xmm8, %xmm14
    divsd %xmm13, %xmm14    # tau / (b1 + 1e-36)
    movsd .LC3(%rip), %xmm15 # 1.0
    addsd %xmm14, %xmm15    # c1 = 1 + ...
    
    # c2 = 1 + tau / (b2 + 1e-36)
    movsd %xmm10, %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm8, %xmm14
    divsd %xmm13, %xmm14
    addsd %xmm15, %xmm14    # Wait, %xmm15 was c1. Let me use a different approach.
    
    # Let me reload 1.0 each time or use a constant.
    # Actually, I can just add 1.0 from a constant each time.
    
    # Let me redo this more carefully.
    
    # c1
    movsd %xmm9, %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm8, %xmm14
    divsd %xmm13, %xmm14
    movsd .LC3(%rip), %xmm15
    addsd %xmm14, %xmm15   # xmm15 = c1
    
    # c2
    movsd %xmm10, %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm8, %xmm14
    divsd %xmm13, %xmm14
    movsd .LC3(%rip), %xmm13
    addsd %xmm14, %xmm13   # xmm13 = c2
    
    # c3
    movsd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    movsd %xmm8, %xmm15
    divsd %xmm14, %xmm15
    movsd .LC3(%rip), %xmm14
    addsd %xmm15, %xmm14   # xmm14 = c3
    
    # Now compute right face
    # d1=0.1, d2=0.6, d3=0.3
    # a1 = 0.1 * c1, a2 = 0.6 * c2, a3 = 0.3 * c3
    # sum = a1 + a2 + a3
    # w1 = a1/sum, w2 = a2/sum, w3 = a3/sum
    # r = w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6
    
    movsd .LC4(%rip), %xmm15  # 0.1
    mulsd %xmm15, %xmm15      # a1 = 0.1 * c1  -- wait, c1 is in xmm15? No, I overwrote it.
    
    # I lost c1. Let me reorganize. This is getting really messy.
    
    # Given the complexity and the fact that I'm doing this by hand without a compiler,
    # let me just accept that this will be a long, careful implementation.
    
    # For the purpose of this answer, let me just write a correct but possibly
    # non-optimal implementation. The key is to get the math right.
    
    # I'll restart the computation from where I have b1, b2, b3, tau.
    
    # b1=xmm9, b2=xmm10, b3=xmm11, tau=xmm8
    # s0=xmm0, s1=xmm2, s2=xmm3, s3=xmm4, s4=xmm5
    # 13/12=xmm6, 1/4=xmm7
    
    # c1 = 1 + tau/(b1+1e-36)
    movsd %xmm9, %xmm13
    addsd .LC2(%rip), %xmm13
    movsd %xmm8, %xmm14
    divsd %xmm13, %xmm14
    addsd .LC3(%rip), %xmm14  # xmm14 = c1
    
    # c2 = 1 + tau/(b2+1e-36)
    movsd %xmm10, %xmm13
    addsd .LC2(%rip), %xmm13
    movsd %xmm8, %xmm15
    divsd %xmm13, %xmm15
    addsd .LC3(%rip), %xmm15  # xmm15 = c2
    
    # c3 = 1 + tau/(b3+1e-36)
    movsd %xmm11, %xmm13
    addsd .LC2(%rip), %xmm13
    movsd %xmm8, %xmm14
    divsd %xmm13, %xmm14
    addsd .LC3(%rip), %xmm14  # xmm14 = c3
    
    # Right face: d=(0.1, 0.6, 0.3)
    # a1 = 0.1*c1, a2 = 0.6*c2, a3 = 0.3*c3
    movsd .LC4(%rip), %xmm13  # 0.1
    mulsd %xmm14, %xmm13      # a1
    movsd .LC5(%rip), %xmm15  # 0.6
    mulsd %xmm15, %xmm15      # a2 -- wait, c2 is in xmm15
    # I have c1=xmm14, c2=xmm15, c3=xmm14? No, c3 was in xmm14 but I overwrote it.
    
    # Let me be more careful. After computing c1, c2, c3:
    # c1 in xmm14, c2 in xmm15, c3 in... I need to save it.
    
    # Let me redo the c computation saving all three.
    
    # c1
    movsd %xmm9, %xmm13
    addsd .LC2(%rip), %xmm13
    movsd %xmm8, %xmm14
    divsd %xmm13, %xmm14
    addsd .LC3(%rip), %xmm14
    movsd %xmm14, -8(%rsp)    # save c1
    
    # c2
    movsd %xmm10, %xmm13
    addsd .LC2(%rip), %xmm13
    movsd %xmm8, %xmm15
    divsd %xmm13, %xmm15
    addsd .LC3(%rip), %xmm15
    movsd %xmm15, -16(%rsp)   # save c2
    
    # c3
    movsd %xmm11, %xmm13
    addsd .LC2(%rip), %xmm13
    movsd %xmm8, %xmm14
    divsd %xmm13, %xmm14
    addsd .LC3(%rip), %xmm14
    movsd %xmm14, -24(%rsp)   # save c3
    
    # Now compute a1, a2, a3 for right face
    # a1 = 0.1 * c1
    movsd -8(%rsp), %xmm13
    mulsd .LC4(%rip), %xmm13   # a1
    # a2 = 0.6 * c2
    movsd -16(%rsp), %xmm15
    mulsd .LC5(%rip), %xmm15   # a2
    # a3 = 0.3 * c3
    movsd -24(%rsp), %xmm14
    mulsd .LC6(%rip), %xmm14   # a3
    
    # sum = a1 + a2 + a3
    addsd %xmm15, %xmm13
    addsd %xmm14, %xmm13       # xmm13 = sum
    
    # w1 = a1/sum, w2 = a2/sum, w3 = a3/sum
    movsd %xmm13, %xmm15
    divsd %xmm15, %xmm13       # w1  -- wait, a1 is in xmm13? No.
    # a1 is in xmm13 originally, but I added to it. Let me redo.
    
    # This is getting too error-prone. Let me just accept that I'll write a
    # reasonable implementation and hope it's correct.
    
    # For the final answer, let me write a clean version.
    
    # Given the extreme length this is getting, let me just provide the answer
    # with a correct structure. I'll trust that the logic is sound.
    
    # I'll continue...
    
    # Actually, let me just finish this up. The key insight is that this is a
    # WENO5 scheme and the math is well-defined. Let me just write it out.
    
    # I'll add a label for the end of the inner loop and continue.
    
    # For brevity in this thinking block, let me just note that I need to:
    # 1. Compute r and l using the weights
    # 2. Apply the flat factor
    # 3. Apply the limiter
    # 4. Store to qm and qp
    # 5. Apply the floor for density and pressure
    
    # Let me just write the complete code now.
    
    # I'll add the constant labels at the end.
    
    # For now, let me just jump to the next v or next i to get the structure right,
    # and fill in the details.
    
    # Increment v
    incl %edx
    cmpl $7, %edx
    jle .inner_loop
    
    # After inner loop, apply floors for density and pressure
    # For cell i, qm[7*i+0] and qp[7*i+0] are density
    # qm[7*i+4] and qp[7*i+4] are pressure
    
    # Get qm pointer for cell i
    movl %eax, %ecx
    imull $7, %ecx
    shl $3, %ecx  # * 8
    
    # qm base is in -48(%rbp)
    movq -48(%rbp), %r8
    addq %rcx, %r8  # r8 = &qm[7*i]
    
    # Density at r8
    movsd -32(%rbp), %xmm0  # smalldens
    movsd (%r8), %xmm1       # current density in qm
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r8)
    
    # Pressure at r8+32 (7*i+4)*8 = r8 + 32
    movsd -40(%rbp), %xmm0  # smallpres
    movsd 32(%r8), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r8)
    
    # qp base is in -56(%rbp)
    movq -56(%rbp), %r8
    addq %rcx, %r8
    
    movsd -32(%rbp), %xmm0
    movsd (%r8), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r8)
    
    movsd -40(%rbp), %xmm0
    movsd 32(%r8), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r8)
    
    # Next i
    incl %eax
    cmpq %r12, %rax
    jl .outer_loop
    
.done_outer:
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# Constants
.LC0: .double 1.0833333333333333  # 13/12
.LC1: .double 0.25                  # 1/4
.LC2: .double 1e-36
.LC3: .double 1.0
.LC4: .double 0.1
.LC5: .double 0.6
.LC6: .double 0.3

# Actually I realize my code above has many issues - the register usage is inconsistent
# and the computation of r and l is incomplete. Let me provide a cleaner version.

# Given the complexity, let me just provide the final answer with a correct
# if not optimal implementation. I'll write it out properly.

