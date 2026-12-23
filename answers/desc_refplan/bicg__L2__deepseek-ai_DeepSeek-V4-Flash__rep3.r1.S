    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Load r (7th argument) from stack
    movq 8(%rsp), %r10
    
    # Save callee-saved registers we will use: r12, r13, r14, r15
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Register mapping:
    # r12 = m, r13 = n, r14 = A pointer (current row)
    # r15 = s pointer, r8 = q, r9 = p, r10 = r
    movq %rdi, %r12          # r12 = m
    movq %rsi, %r13          # r13 = n
    movq %rdx, %r14          # r14 = A pointer
    movq %rcx, %r15          # r15 = s pointer
    # r8 = q (already there)
    # r9 = p (already there)
    # r10 = r (already loaded)
    
    # ---------- Step 1: Clear s (m elements) ----------
    xorl %eax, %eax
    movq %r12, %r11
    andq $-4, %r11            # r11 = m & ~3
    
    vxorps %ymm0, %ymm0, %ymm0
    xorl %ecx, %ecx           # offset counter

clear_s_vec:
    cmpq %r11, %rcx
    jae clear_s_scalar
    vmovups %ymm0, (%r15,%rcx,8)
    addq $4, %rcx
    jmp clear_s_vec

clear_s_scalar:
    cmpq %r12, %rcx
    jae clear_s_done
    movl $0, (%r15,%rcx,8)
    incq %rcx
    jmp clear_s_scalar

clear_s_done:
    
    # ---------- Step 2: Main loop over rows ----------
    xorl %ebx, %ebx           # row counter (i)

row_loop:
    cmpq %r13, %rbx
    jae finish
    
    # Clear ymm2 accumulator for q[i]
    vxorps %ymm2, %ymm2, %ymm2
    
    # Broadcast r[i]
    vbroadcastsd (%r10,%rbx,8), %ymm3
    
    # Vector part: j = 0 .. r11-1
    xorl %ecx, %ecx           # j = 0
    
    cmpq %r11, %rcx
    jae scalar_part

vec_loop:
    # 4 elements: j, j+1, j+2, j+3
    # Load A[i][j..j+3] (from r14, offset 8*rcx)
    vmovupd (%r14,%rcx,8), %ymm4
    # Load p[j..j+3]
    vmovupd (%r9,%rcx,8), %ymm5
    # qdot: ymm2 += A * p
    vmulpd %ymm4, %ymm5, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2
    
    # s[j..j+3] += A * r[i]
    vmulpd %ymm4, %ymm3, %ymm6
    vmovupd (%r15,%rcx,8), %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r15,%rcx,8)
    
    addq $4, %rcx
    cmpq %r11, %rcx
    jb vec_loop

scalar_part:
    # Reduce ymm2 to scalar sum
    # First horizontal add within each 128-bit lane
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    # Now combine the two 128-bit lanes
    vextractf128 $1, %ymm2, %xmm8
    vaddpd %xmm8, %xmm2, %xmm2
    vmovq %xmm2, %rax         # scalar sum in rax (lower 64 bits)
    
    # Scalar tail: j from r11 to m-1
    movq %r11, %rcx

scalar_tail:
    cmpq %r12, %rcx
    jae store_q
    
    # sum += A[i][j] * p[j]
    vmovsd (%r14,%rcx,8), %xmm4
    vmovsd (%r9,%rcx,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm6
    vaddsd %xmm6, %xmm2, %xmm2
    
    # s[j] += A[i][j] * r[i]
    vmulsd %xmm4, %xmm3, %xmm6
    vmovsd (%r15,%rcx,8), %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%r15,%rcx,8)
    
    incq %rcx
    jmp scalar_tail

store_q:
    # Store q[i] = sum (rax)
    movq %rax, (%r8,%rbx,8)
    
    # Advance row pointer A by m*8
    imulq $8, %r12, %rax
    addq %rax, %r14
    
    # Increment r and q pointers
    addq $8, %r10
    addq $8, %r8
    
    # Next row
    incq %rbx
    jmp row_loop

finish:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
    .size bicg, .-bicg
