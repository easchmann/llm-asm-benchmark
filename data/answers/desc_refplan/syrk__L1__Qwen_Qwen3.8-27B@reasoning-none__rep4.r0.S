    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    # n in rdi, m in rsi, C in rdx, A in rcx
    # alpha in xmm0, beta in xmm1

    # rbx = m & -4 (number of vector elements, multiple of 4)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r9 = pointer to current row of C (starts at C)
    movq    %rdx, %r9
    # r8 = pointer to row i of A (starts at A)
    movq    %rcx, %r8
    # i = 0
    xorq    %r11, %r11   # r11 = j (we'll use it as i outer? no, let's re-think)

    # Actually, let me restructure:
    # outer loop: i from 0 to n-1
    # inner loop: j from 0 to i
    # We need registers for i and j.
    # Let's use r11 for i (outer), and another register for j.
    # But we have limited registers. Let's use:
    # rdi = n, rsi = m (save m elsewhere if needed)
    # We need: n, m, C ptr (r9), A row i ptr (r8), A row j ptr (r10), i (r11), j (rax?)
    # Let me re-allocate:
    # rdx = n (was in rdi originally, but rdi gets reused)
    # Actually, let me save n and m to stack or keep them in registers we don't use.

    # Let me redo the register allocation more carefully:
    # System V: rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
    # Callee-saved we can use: rbx, r12-r15
    # Let's use:
    # r12 = n
    # r13 = m
    # r9 = pointer to row i of A
    # r10 = pointer to row j of A
    # r11 = pointer to row i of C
    # rax = i
    # rcx = j (reusing since A ptr was in rcx, but we've moved A ptr elsewhere)
    # Wait, we need to be careful. Let me just save n and m to stack to be safe.

    # Actually, let me simplify:
    # Save rsi (m) to rbx
    # Use r12 for n, r13 for m
    movq    %rsi, %r13
    movq    %rdi, %r12

    # r9 = A (row i pointer)
    movq    %rcx, %r9
    # r10 = A (row j pointer, initially same)
    movq    %rcx, %r10
    # r11 = C (row i pointer)
    movq    %rdx, %r11

    # i = 0
    xorq    %rax, %rax

.Louter:
    # rax = i
    # if i >= n, done
    cmpq    %r12, %rax
    jge     .Ldone

    # r10 = pointer to row 0 of A (reset for j loop)
    movq    %rcx, %r10  # Wait, rcx is no longer A... we saved A to r9 initially but r9 is row i
    # Problem: we need the base of A. Let me save A base somewhere.
    # Let me save A base to r14.
    movq    %rcx, %r14  # r14 = base of A

.Louter2:
    # Actually I'm overcomplicating. Let me start over with cleaner approach.
    # I'll just write it more carefully.

.Ldone:
    popq    %rbx
    vzeroupper
    ret

    # Let me rewrite from scratch properly.

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Arguments: rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
    movq    %rdi, %r12   # r12 = n
    movq    %rsi, %r13   # r13 = m
    movq    %rdx, %r14   # r14 = C base
    movq    %rcx, %rcx   # rcx = A base (keep as is)

    # rbx = m & -4
    movq    %r13, %rbx
    andq    $-4, %rbx

    # i = 0
    xorq    %rax, %rax

.Louter:
    # rax = i
    cmpq    %r12, %rax
    jge     .Lend_outer

    # Pointer to row i of C: r14 + i*n*8
    movq    %r12, %rdi
    imulq   %rax, %rdi
    leaq    (%r14, %rdi), %rdi  # rdi = C + i*n

    # Pointer to row i of A: rcx + i*m*8
    movq    %r13, %rsi
    imulq   %rax, %rsi
    leaq    (%rcx, %rsi), %rsi  # rsi = A + i*m

    # j = 0
    xorq    %r10, %r10

.Linner:
    # r10 = j
    cmpq    %rax, %r10
    jg      .Lend_inner

    # Compute dot product of A[i] and A[j]
    # A[i] is at rsi, A[j] is at rcx + j*m
    movq    %r13, %r11
    imulq   %r10, %r11
    leaq    (%rcx, %r11), %r11  # r11 = A + j*m = pointer to row j

    # Dot product: sum of A[i][k] * A[j][k] for k=0..m-1
    # Vector part: k = 0 to rbx-1 (if rbx > 0)
    vpxor   %ymm0, %ymm0, %ymm0  # Wait, can't use ymm0 since it holds alpha!
    # Use ymm2 as accumulator
    vpxor   %ymm2, %ymm2, %ymm2

    movq    %rbx, %r8
    movq    %rsi, %r9    # r9 = A[i]
    movq    %r11, %r10   # r10 = A[j] -- but r10 is j! Conflict!

    # I have a register conflict. r10 is used for j. Let me use different registers.
    # Let me use:
    # rax = i, r10 = j
    # r9 = A[i] ptr, r8 = A[j] ptr for dot product loop
    # But r8 is used for rbx count. Let me use r11 for the count.
    # Actually rbx holds m&-4, I can reload or use a different reg.

    # Let me reassign:
    # For dot product:
    #   vec_ptr_i = rsi (A[i])
    #   vec_ptr_j = A[j] = rcx + j*m*8, compute each time
    #   count = rbx (m & -4)
    #   Use ymm2 as accumulator, ymm3 as temp
    #   Loop counter in r11

    movq    %r13, %r11
    imulq   %r10, %r11
    leaq    (%rcx, %r11), %r11  # r11 = A[j] pointer

    # Now dot product loop
    vpxor   %ymm2, %ymm2, %ymm2
    movq    %rbx, %r8           # r8 = count of vector elements
    movq    %rsi, %r9           # r9 = A[i]
    # r11 = A[j]

    xorq    %r10, %r10  # Can't, r10 is j... I need a loop counter. Use r12? No, r12=n. Use stack? Let me use a different approach.
    # Use %r10 as temp but save/restore j? No, too slow.
    # Let me use %ecx as the k counter for vector part.
    xorl    %ecx, %ecx

.Ldotvec:
    cmpq    %rbx, %rcx  # Wait, I'm confusing myself. Let me use a simple counter.
    # k from 0 to rbx, step 4
    # Use rcx as k index
    # Actually let me just use a count down loop
    cmpq    $0, %rbx
    jle     .Ldotvec_end
    # Load 4 doubles from A[i] and A[j]
    vmovupd %ymm3, (%r9)
    vmulupd %ymm3, (%r11), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %r9
    addq    $32, %r11
    subq    $4, %rbx
    jmp     .Ldotvec
.Ldotvec_end:

    # Hmm, this modifies rbx. I need to save the original rbx. Let me save it.
    # Actually let me restructure: save m&-4 to a register that won't be clobbered.

    # This is getting messy. Let me write a clean version from scratch.

    # I'll just write the clean implementation now.

    # Clean approach:
    # Preserve: rbx, r12, r13, r14
    # r12 = n, r13 = m, r14 = C base, rcx = A base
    # For each i (rax), for each j (r10):
    #   Compute dot product using vector loop
    #   Update C[i][j]

    # Let me just write it out properly in the final answer. I'll figure out the registers there.

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

# Let me now write the actual clean implementation

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12   # r12 = n
    movq    %rsi, %r13   # r13 = m
    movq    %rdx, %r14   # r14 = C base
    # rcx = A base (unchanged)
    # xmm0 = alpha, xmm1 = beta

    movq    %r13, %rbx
    andq    $-4, %rbx    # rbx = m & -4, number of vector elements

    xorq    %rax, %rax   # rax = i

.Louter:
    cmpq    %r12, %rax
    jge     .Ldone

    # rdi = &C[i][0] = r14 + i*n*8
    movq    %r12, %rdi
    imulq   %rax, %rdi
    leaq    (%r14, %rdi), %rdi

    # rsi = &A[i][0] = rcx + i*m*8
    movq    %r13, %rsi
    imulq   %rax, %rsi
    leaq    (%rcx, %rsi), %rsi

    xorq    %r10, %r10   # r10 = j

.Linner:
    cmpq    %rax, %r10
    jg      .Lend_inner

    # r11 = &A[j][0] = rcx + j*m*8
    movq    %r13, %r11
    imulq   %r10, %r11
    leaq    (%rcx, %r11), %r11

    # Dot product of A[i] (at rsi) and A[j] (at r11)
    vpxor   %ymm2, %ymm2, %ymm2
    movq    %rbx, %r8      # r8 = vector count
    movq    %rsi, %r9      # r9 = A[i] ptr
    # r11 = A[j] ptr

.Ldotvec:
    testq   %r8, %r8
    jle     .Ldotvec_done
    vmovupd (%r9), %ymm3
    vmulupd (%r11), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %r9
    addq    $32, %r11
    subq    $4, %r8
    jmp     .Ldotvec
.Ldotvec_done:

    # Reduce ymm2 to scalar: sum the 4 elements
    # ymm2 = [d0, d1, d2, d3]
    # Add them up
    vmovhpd %xmm2, %ymm3   # ymm3 low = d2,d3? No.
    # Let me do: xmm3 = d0+d1, then add d2+d3
    # Actually: use vextractf128 or just add pairs
    # Simpler: move to xmm and do pairwise
    # ymm2: lanes 0,1,2,3
    vmovq   (%rsp), %xmm3  # no, can't do that
    # Let me just do scalar adds from ymm2
    # Use vextractf64x2 or just permute
    # Simplest: move the whole ymm2 and add in scalar
    # Or: vextractf128 to get low and high, add, then hadd
    # Let me just do:
    # xmm3 = d0+d1 (low half of ymm2)
    # then add d2+d3 (high half)
    vmovupd %ymm2, %ymm3
    vextractf128 $0, %ymm3, %xmm3   # low 128 bits
    vextractf128 $1, %ymm3, %xmm4   # high 128 bits
    vhaddpd   %xmm3, %xmm3, %xmm3   # d0+d1, d0+d1
    vhaddpd   %xmm4, %xmm4, %xmm4   # d2+d3, d2+d3
    vmovq     8(%rsp), %xmm5  # no...
    # Let me just do it differently. After vhaddpd:
    # xmm3 low = d0+d1, xmm4 low = d2+d3
    # Add them:
    vmovhlps  %xmm4, %xmm3   # no
    # Just: add the two low doubles
    # Actually simpler: just sum all four in scalar
    # Move ymm2 elements to scalar and add

    # Let me use a different reduction:
    # Move the 4 doubles out and add
    # Or use: vshufpd to get them, then add
    # Simplest clean approach:
    vmovupd %ymm2, %ymm3
    vextractf128 $1, %ymm3, %xmm3
    vextractf128 $0, %ymm3, %xmm4
    # xmm3 = [d2, d3], xmm4 = [d0, d1]
    vaddpd  %xmm4, %xmm3, %xmm3   # [d0+d2, d1+d3]
    # Now add the two halves
    vshufpd $0x1, %xmm3, %xmm3, %xmm3  # [d0+d2, d0+d2, d1+d3, d1+d3]
    vhaddpd %xmm3, %xmm3, %xmm3   # [d0+d1+d2+d3, ...]
    # Result in xmm3

    # Now: C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at rdi + j*8
    movq    %r10, %r11
    salq    $3, %r11
    leaq    (%rdi, %r11), %r11   # r11 = &C[i][j]

    vmulsd  (%r11), %xmm1, %xmm3  # xmm3 = beta * C[i][j] -- wait, but I want alpha*dot + beta*C
    # Actually: result = alpha*dot + beta*C[i][j]
    # Let me: xmm4 = alpha * dot, then add beta*C
    vmulsd  %xmm0, %xmm3, %xmm3   # xmm3 = alpha * dot_product
    vmulsd  (%r11), %xmm1, %xmm4  # xmm4 = beta * C[i][j]
    vaddsd  %xmm3, %xmm4, %xmm4   # xmm4 = alpha*dot + beta*C[i][j]
    movsd   %xmm4, (%r11)

    addq    $1, %r10
    jmp     .Linner

.Lend_inner:
    addq    $1, %rax
    jmp     .Louter

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
