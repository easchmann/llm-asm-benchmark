	.text
	.globl bicg
	.type bicg, @function

bicg:
    # System V calling convention:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # 7th argument r is at 8(%rsp)

    # Save callee-saved registers we will use: rbx, rbp, r12, r13, r14, r15
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Map arguments to callee-saved or other safe registers
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = s
    # rbx = q
    # rbp = r
    # r11 = p  (caller-saved, but we keep it in r9 and don't clobber r9; or we can move p to a callee-saved too? 
    #          Actually, r9 is caller-saved. We should move p to a callee-saved register if we use many instructions, 
    #          but here we can just keep it in r9 and not clobber it. However, r9 is not preserved by callee.
    #          Since we are the callee, we are free to clobber r9, but we need p throughout.
    #          Let's move p to r11? r11 is caller-saved.
    #          Let's move p to r12? No, r12 is m.
    #          Let's move p to rbx? No, rbx is q.
    #          Let's move p to r13? No, r13 is n.
    #          Let's move p to r14? No, r14 is A.
    #          Let's move p to r15? No, r15 is s.
    #          We have r12, r13, r14, r15, rbx, rbp available.
    #          Arguments: m, n, A, s, q, p, r.
    #          m -> r12
    #          n -> r13
    #          A -> r14
    #          s -> r15
    #          q -> rbx
    #          p -> rbp? No, rbp is usually stack frame pointer, but we can use it.
    #          r -> we need another register.
    #          Let's use:
    #          r12 = m
    #          r13 = n
    #          r14 = A
    #          r15 = s
    #          rbx = q
    #          rbp = r
    #          r9 = p (caller-saved, we will not clobber it, or we can just use it directly. 
    #                 But if we use r9 for something else, we lose it. 
    #                 Let's assume we keep p in r9 and just be careful. 
    #                 Actually, we might clobber r9 in vector loads/stores? No, vector registers are separate.
    #                 Integer register r9 is separate from xmm/ymm. So r9 is safe as long as we don't move it.)

    movq %rdi, %r12        # r12 = m
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = A
    movq %rcx, %r15        # r15 = s
    movq %r8,  %rbx        # rbx = q
    movq 8(%rsp), %rbp     # rbp = r (7th arg)
    # p is in r9, we keep it there.

    # Compute m & ~3 for vector loop bounds
    # We need m_aligned = m & ~3
    # Let's use a temporary register, e.g., rax or rcx.
    # We will use rcx as a temporary for m_aligned in the clear loop, and recompute or store it.
    # Actually, let's just compute it once and store in a register we don't need later?
    # We need m for the scalar tail.
    # Let's store m_aligned in r11? r11 is caller-saved.
    # Or just recompute m_aligned each time in the main loop? It's cheap.

    # Step 1: Clear s to 0.0
    # s is in r15, length m in r12.
    movq $0, %rax           # index j
    cmpq $0, %r12
    jle .clear_s_done

    # Vector part of clearing s
    movq %r12, %rcx         # rcx = m
    andq $-4, %rcx          # rcx = m & ~3

.cmp_s_vec:
    cmpq %rcx, %rax
    jge .clear_s_scalar
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rax,8)
    addq $4, %rax
    jmp .cmp_s_vec

.clear_s_scalar:
    cmpq %r12, %rax
    jge .clear_s_done
.clear_s_loop:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%rax,8)
    addq $1, %rax
    cmpq %r12, %rax
    jl .clear_s_loop

.clear_s_done:
    cmpq $0, %r13
    jle .done

.main_loop:
    # Load r[i] and broadcast to ymm3
    movsd (%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm3   # ymm3 = r[i] broadcast

    # Initialize ymm2 to 0 for dot product accumulator
    vxorpd %ymm2, %ymm2, %ymm2

    # Initialize scalar accumulator for tail
    vxorpd %xmm2, %xmm2, %xmm2

    # Vector part of inner loop: j from 0 to (m & ~3), step 4
    movq $0, %rax  # j = 0
    movq %r12, %rcx   # rcx = m
    andq $-4, %rcx    # rcx = m & ~3

    cmpq $0, %rcx
    je .scalar_part_start

.vector_loop:
    # Load A[i][j..j+3]
    vmovupd (%r14,%rax,8), %ymm4
    # Load p[j..j+3]
    vmovupd (%r9,%rax,8), %ymm5

    # ymm2 += A * p
    vmulpd %ymm5, %ymm4, %ymm1    # ymm1 = A * p
    vaddpd %ymm1, %ymm2, %ymm2   # ymm2 += A * p

    # s[j..j+3] += A * r[i]
    vmulpd %ymm3, %ymm4, %ymm1    # ymm1 = A * r[i]
    vmovupd (%r15,%rax,8), %ymm5 # load s[j..j+3]
    vaddpd %ymm1, %ymm5, %ymm5   # s += A*r[i]
    vmovupd %ymm5, (%r15,%rax,8)  # store s[j..j+3]

    addq $4, %rax
    cmpq %rcx, %rax
    jl .vector_loop

.scalar_part_start:
    # Scalar part: from rax to m-1
    cmpq %r12, %rax
    je .reduce_q

.scalar_loop:
    # Load A[i][j]
    movsd (%r14,%rax,8), %xmm4
    # Load p[j]
    movsd (%r9,%rax,8), %xmm1

    # q += A * p[j]
    vmulsd %xmm4, %xmm1, %xmm0   # xmm0 = A * p[j]
    vaddsd %xmm0, %xmm2, %xmm2  # accumulate q

    # s[j] += A * r[i]
    movsd (%rbp), %xmm1          # r[i]
    vmulsd %xmm4, %xmm1, %xmm0  # xmm0 = A * r[i]
    movsd (%r15,%rax,8), %xmm1  # load s[j]
    vaddsd %xmm0, %xmm1, %xmm0  # s[j] += A*r[i]
    vmovsd %xmm0, (%r15,%rax,8)  # store s[j]

    addq $1, %rax
    cmpq %r12, %rax
    jl .scalar_loop

.reduce_q:
    # Reduce ymm2 to scalar
    # ymm2 = [a0, a1, a2, a3]
    # Extract high 128 bits: xmm1 = [a2, a3]
    vextractf128 $1, %ymm2, %xmm1
    # Add: xmm2_low = [a0, a1] + [a2, a3]
    vaddpd %xmm1, %xmm2, %xmm2   # xmm2 = [a0+a2, a1+a3]

    # Now add the two doubles in xmm2
    vshufpd $0x01, %xmm2, %xmm2, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2   # xmm2 = [a0+a1+a2+a3, ...]

    # Store q[i] = xmm2
    vmovsd %xmm2, (%rbx)

    # Advance pointers
    # A += m * 8 bytes
    lea (%r14, %r12, 8), %r14   # A += m * 8
    addq $8, %rbx                # q += 8
    addq $8, %rbp               # r += 8
    decq %r13                   # n--
    jnz .main_loop

.done:
    vzeroupper
    
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

	.size bicg, .-bicg
