    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Load r (7th argument) from stack
    movq 8(%rsp), %r10
    
    # Registers:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r
    # Use r11 as m & ~3, rax as loop counters, etc.
    # Keep m, n, A, s, q, p, r in their original registers where possible,
    # but we need to track them carefully since they get overwritten.
    
    # Save m, n, A pointers in callee-safe ways? Actually we can use caller-saved
    # and just not clobber them until needed.
    
    # Move parameters to safe registers:
    # r11 = m (will be needed often)
    # r12 = n (will be needed as loop bound)
    # r13 = row stride (8*m)
    # Use r14 for A row pointer, r15 for s, but those are callee-saved too.
    # Actually, let's avoid callee-saved entirely and manage carefully.
    
    # Let's use:
    # rbx will NOT be used
    # Keep m in r11, n in r12
    # But r12 is callee-saved. We must push/pop it.
    # Simpler: just push r12, r13, r14, r15, but avoid rbx.
    
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    
    movq %rdi, %r11          # r11 = m
    movq %rsi, %r12          # r12 = n
    movq %rdx, %r14          # r14 = A pointer (current row)
    movq %rcx, %r15          # r15 = s pointer
    
    # r8 = q, r9 = p, r10 = r (unchanged)
    
    # ---------- Step 1: Clear s (m elements) ----------
    movq %r11, %rax
    andq $-4, %rax            # rax = m & ~3
    movq %rax, %rbp           # rbp = vector limit (m & ~3)
    
    vxorps %ymm0, %ymm0, %ymm0
    xorl %ecx, %ecx          # offset counter

clear_s_vec:
    cmpq %rbp, %rcx
    jae clear_s_scalar
    vmovups %ymm0, (%r15,%rcx,8)
    addq $4, %rcx
    jmp clear_s_vec

clear_s_scalar:
    cmpq %r11, %rcx
    jae clear_s_done
    movl $0, (%r15,%rcx,8)
    incq %rcx
    jmp clear_s_scalar

clear_s_done:
    
    # ---------- Step 2: Main loop over rows ----------
    xorl %ebx, %ebx           # row counter (i)  -- but rbx is callee-saved!
    # Use %r13 as row counter instead
    xorl %r13d, %r13d         # row counter = 0

row_loop:
    cmpq %r12, %r13
    jae finish
    
    # Clear ymm2 accumulator for q[i]
    vxorps %ymm2, %ymm2, %ymm2
    
    # Broadcast r[i]
    vbroadcastsd (%r10,%r13,8), %ymm3
    
    # Vector part: j = 0 .. vector_limit-1
    xorl %ecx, %ecx           # j = 0
    
    cmpq %rbp, %rcx
    jae scalar_part

vec_loop:
    # 4 elements: j, j+1, j+2, j+3
    vmovupd (%r14,%rcx,8), %ymm4     # A[i][j..j+3]
    vmovupd (%r9,%rcx,8), %ymm5      # p[j..j+3]
    # qdot: ymm2 += A * p
    vmulpd %ymm4, %ymm5, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2
    
    # s[j..j+3] += A * r[i]
    vmulpd %ymm4, %ymm3, %ymm6
    vmovupd (%r15,%rcx,8), %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r15,%rcx,8)
    
    addq $4, %rcx
    cmpq %rbp, %rcx
    jb vec_loop

scalar_part:
    # Reduce ymm2 to scalar sum in xmm2 (low 128 bits)
    # Combine upper and lower 128-bit lanes first
    vextractf128 $1, %ymm2, %xmm0
    vaddpd %xmm0, %xmm2, %xmm2    # sum of both lanes in xmm2
    # Now horizontal add within xmm2 (2 doubles)
    vhaddpd %xmm2, %xmm2, %xmm2
    # Now xmm2[0] = sum of all 4 elements
    
    # Scalar tail: j from vector_limit to m-1
    movq %rbp, %rcx

scalar_tail:
    cmpq %r11, %rcx
    jae store_q
    
    # sum += A[i][j] * p[j]
    vmovsd (%r14,%rcx,8), %xmm4
    vmovsd (%r9,%rcx,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm6
    vaddsd %xmm6, %xmm2, %xmm2
    
    # s[j] += A[i][j] * r[i]
    # Need r[i] as scalar in xmm3's low double
    # xmm3 has r[i] broadcast, so low double of xmm3 is fine
    vmulsd %xmm4, %xmm3, %xmm6
    vmovsd (%r15,%rcx,8), %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%r15,%rcx,8)
    
    incq %rcx
    jmp scalar_tail

store_q:
    # Store q[i] = sum (xmm2[0])
    vmovsd %xmm2, (%r8,%r13,8)
    
    # Advance row pointer A by m*8
    imulq $8, %r11, %rax
    addq %rax, %r14
    
    # Increment r and q pointers
    addq $8, %r10
    addq $8, %r8
    
    # Next row
    incq %r13
    jmp row_loop

finish:
    vzeroupper
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
    .size bicg, .-bicg
