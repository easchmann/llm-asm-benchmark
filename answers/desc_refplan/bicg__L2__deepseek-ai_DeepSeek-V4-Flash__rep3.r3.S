    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Load r (7th argument) from stack
    movq 8(%rsp), %r10
    
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Store sizes and pointers in callee-saved registers
    movq %rdi, %rbx          # rbx = m
    movq %rsi, %rbp          # rbp = n
    movq %rdx, %r12          # r12 = A (base pointer)
    movq %rcx, %r13          # r13 = s
    movq %r8, %r14           # r14 = q
    movq %r9, %r15           # r15 = p
    # r10 = r (already loaded)
    
    # ---------- Step 1: Clear s (m elements) ----------
    movq %rbx, %rax
    andq $-4, %rax            # rax = m & ~3 (vector limit)
    movq %rax, %r11           # r11 = vector limit
    
    vxorps %ymm0, %ymm0, %ymm0
    xorl %ecx, %ecx          # offset counter = 0

clear_s_vec:
    cmpq %r11, %rcx
    jae clear_s_scalar
    vmovups %ymm0, (%r13,%rcx,8)
    addq $4, %rcx
    jmp clear_s_vec

clear_s_scalar:
    cmpq %rbx, %rcx
    jae clear_s_done
    movl $0, (%r13,%rcx,8)
    incq %rcx
    jmp clear_s_scalar

clear_s_done:
    
    # ---------- Step 2: Main loop over rows ----------
    xorl %r8d, %r8d           # r8d = row counter (i) = 0

row_loop:
    cmpq %rbp, %r8
    jae finish
    
    # Compute row pointer for current row: A + i*m
    movq %r8, %rax
    imulq %rbx, %rax          # rax = i * m
    shlq $3, %rax             # rax = i * m * 8
    leaq (%r12,%rax), %rcx    # rcx = current row pointer
    
    # Clear ymm2 accumulator for q[i]
    vxorps %ymm2, %ymm2, %ymm2
    
    # Broadcast r[i]
    vbroadcastsd (%r10,%r8,8), %ymm3
    
    # Vector part: j = 0 .. vector_limit-1
    xorl %eax, %eax           # j = 0
    
    cmpq %r11, %rax
    jae scalar_part

vec_loop:
    # 4 elements: j, j+1, j+2, j+3
    vmovupd (%rcx,%rax,8), %ymm4     # A[i][j..j+3]
    vmovupd (%r15,%rax,8), %ymm5      # p[j..j+3]
    # qdot: ymm2 += A * p
    vmulpd %ymm4, %ymm5, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2
    
    # s[j..j+3] += A * r[i]
    vmulpd %ymm4, %ymm3, %ymm6
    vmovupd (%r13,%rax,8), %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)
    
    addq $4, %rax
    cmpq %r11, %rax
    jb vec_loop

scalar_part:
    # Reduce ymm2 to scalar sum in xmm2 (low 128 bits)
    vextractf128 $1, %ymm2, %xmm0
    vaddpd %xmm0, %xmm2, %xmm2    # sum of both lanes in xmm2
    # Now horizontal add within xmm2 (2 doubles)
    vhaddpd %xmm2, %xmm2, %xmm2
    # Now xmm2[0] = sum of all 4 elements
    
    # Scalar tail: j from vector_limit to m-1
    movq %r11, %rax

scalar_tail:
    cmpq %rbx, %rax
    jae store_q
    
    # sum += A[i][j] * p[j]
    vmovsd (%rcx,%rax,8), %xmm4
    vmovsd (%r15,%rax,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm6
    vaddsd %xmm6, %xmm2, %xmm2
    
    # s[j] += A[i][j] * r[i]
    vmulsd %xmm4, %xmm3, %xmm6
    vmovsd (%r13,%rax,8), %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%r13,%rax,8)
    
    incq %rax
    jmp scalar_tail

store_q:
    # Store q[i] = sum (xmm2[0])
    vmovsd %xmm2, (%r14,%r8,8)
    
    # Next row
    incq %r8
    jmp row_loop

finish:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size bicg, .-bicg
