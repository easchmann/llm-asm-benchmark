    .text
    .globl trmm
    .type trmm, @function

trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    # A is m x m, B is m x n, both row-major.
    # A is unit lower triangular.
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save alpha
    movsd (%rsp, 40), %xmm7   # alpha is at offset 40 from rbp? Let me reconsider.
    
    # Actually, let's use a cleaner approach.
    # Arguments:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A pointer
    # rcx = B pointer
    
    # Let's set up local variables.
    # We'll use:
    # rbx = m
    # r12 = n
    # r13 = A base
    # r14 = B base
    # xmm7 = alpha
    
    movq %rdi, %rbx
    movq %rsi, %r12
    movq %rdx, %r13
    movq %rcx, %r14
    movsd %xmm0, %xmm7
    
    # For each row i of B (i from 0 to m-1)
    #   For each column j of B (j from 0 to n-1)
    #     B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
    
    # Let's iterate i from 0 to m-1.
    # For each i, we need to compute for all j.
    
    # Outer loop: i = 0, 1, ..., m-1
    xorl %eax, %eax          # i = 0
    cmpl %ebx, %eax
    jge .Ldone_i             # if i >= m, done
    
    .Lloop_i:
        # For this i, compute new values for B[i][j] for all j.
        # sum_j = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
        # We'll accumulate the sum in an XMM register for each j.
        
        # We can process multiple j's at once using SIMD if n allows.
        # But let's keep it simple: process j one at a time, or in batches.
        
        # Let's use a simpler approach: for each j, compute the sum.
        # To use SIMD, we can load a vector of B[k][j..j+7] for some k,
        # but A[k][i] is a scalar. So we'd multiply a vector by a scalar.
        
        # Actually, for a fixed i and varying j, the term A[k][i] * B[k][j]
        # uses the same A[k][i] for all j. So for each k > i, we load A[k][i]
        # (a scalar) and multiply it with a vector of B[k][*] (for j, j+1, ..., j+7).
        
        # Let's try to vectorize over j.
        
        # Number of j's that can be processed in 8-wide chunks:
        movq %r12, %r15      # r15 = n
        shrq $3, %r15        # r15 = n / 8
        andq $7, %r12, %r15  # no, that's wrong.
        
        # Let me redo: 
        # r12 = n (original)
        # Let's compute n_chunks = n >> 3, remainder = n & 7
        movq %r12, %r15
        shrq $3, %r15        # r15 = n / 8
        andq $7, %r12        # r12 = n % 8
        
        # For the main part (8-wide), we'll do chunks.
        # For the remainder, we'll do scalar.
        
        # First, handle 8-wide chunks.
        testq %r15, %r15
        jz .Lhandle_remainder
        
        # j = 0
        xorl %esi, %esi      # j = 0
        
        .Lloop_j_vec:
            # For j, j+1, ..., j+7:
            # sum = B[i][j..j+7]
            # Then for k = i+1 to m-1:
            #   sum += A[k][i] * B[k][j..j+7]
            
            # Load B[i][j..j+7]
            leaq (%r14, %rax, 8), %r8    # r8 = &B[i][0], but we need to scale by n.
            # B[i][j] is at r14 + i*n*8 + j*8
            # So &B[i][j] = r14 + (i*n + j)*8
            
            # Let's compute offset = (i * n + j) * 8
            # We have i in rax, n in... we need n. Let me save n separately.
            
            # Let me restructure. I'll save n in a register.
            # Actually, I overwrote r12. Let me use a different approach.
            
            # Let me restart the logic more carefully.
            jmp .Lrestart
    
    .Lrestart:
        # Let me rewrite this more carefully.
        # I'll use:
        # rbx = m
        # r13 = n  (original n)
        # r14 = A
        # r15 = B
        # xmm7 = alpha
        # rax = i
        # esi or similar for j
        
        # This is getting messy. Let me write it from scratch.
        
        # Let me just do a straightforward triple loop with scalar arithmetic
        # but use SSE2 for the inner sum where possible.
        
        # Actually, let me just do it simply:
        # for i = 0 to m-1:
        #   for j = 0 to n-1:
        #     sum = B[i][j]
        #     for k = i+1 to m-1:
        #       sum += A[k][i] * B[k][j]
        #     B[i][j] = alpha * sum
        
        # This is O(m^2 * n) which is what the problem asks for.
        
        # Let me implement this cleanly.
        
        # I'll reload the arguments properly.
        movq %rdi, %rbx      # m
        movq %rsi, %r12      # n
        movq %rdx, %r13      # A
        movq %rcx, %r14      # B
        movsd %xmm0, %xmm7   # alpha
        
        xorl %eax, %eax      # i = 0
        cmpl %ebx, %eax
        jge .Ldone_i2
        
    .Lloop_i2:
        # i = rax
        # For each j
        xorl %esi, %esi      # j = 0
        cmpl %r12d, %esi
        jge .Lnext_i2
        
    .Lloop_j2:
        # j = esi
        # sum = B[i][j]
        # &B[i][j] = r14 + (i * n + j) * 8
        # Let's compute idx = i * n + j
        # i is in rax, n is in r12
        movq %rax, %r8
        imulq %r12, %r8      # r8 = i * n
        addq %rsi, %r8       # r8 = i * n + j
        shlq $3, %r8         # r8 = (i*n + j) * 8
        leaq (%r14, %r8), %r8  # r8 = &B[i][j]
        movsd (%r8), %xmm1   # xmm1 = B[i][j]
        
        # Now for k = i+1 to m-1:
        #   sum += A[k][i] * B[k][j]
        # 
        # k starts at i+1
        movq %rax, %r9       # k = i
        incq %r9             # k = i + 1
        cmpl %ebx, %r9d      # compare k with m (but r9 is 64-bit, ebx is 32-bit)
        # Actually, m could be large. Let me use 64-bit compare.
        # Let me store m in a 64-bit register.
        # rbx = m (64-bit)
        
        # Let me redo: use r10 = k, and compare with rbx.
        movq %rax, %r10
        incq %r10            # k = i + 1
        
        # Check if k < m
        cmpl %ebx, %r10d
        jge .Lno_inner_k     # if k >= m, no inner loop
        
    .Linner_k:
        # k = r10
        # A[k][i] is at r13 + (k * m + i) * 8
        # B[k][j] is at r14 + (k * n + j) * 8
        
        # Compute &A[k][i]:
        movq %r10, %r11
        imulq %rbx, %r11     # r11 = k * m
        addq %rax, %r11      # r11 = k * m + i
        shlq $3, %r11        # * 8
        leaq (%r13, %r11), %r11  # &A[k][i]
        movsd (%r11), %xmm2  # xmm2 = A[k][i]
        
        # Compute &B[k][j]:
        movq %r10, %r11
        imulq %r12, %r11     # r11 = k * n
        addq %rsi, %r11      # r11 = k * n + j
        shlq $3, %r11        # * 8
        leaq (%r14, %r11), %r11  # &B[k][j]
        movsd (%r11), %xmm3  # xmm3 = B[k][j]
        
        # xmm1 += xmm2 * xmm3
        mulsd %xmm3, %xmm2
        addsd %xmm2, %xmm1
        
        # k++
        incq %r10
        cmpl %ebx, %r10d
        jl .Linner_k
        
    .Lno_inner_k:
        # B[i][j] = alpha * sum
        mulsd %xmm7, %xmm1
        # Store back to B[i][j]
        movq %rax, %r8
        imulq %r12, %r8      # r8 = i * n
        addq %rsi, %r8       # r8 = i * n + j
        shlq $3, %r8         # * 8
        leaq (%r14, %r8), %r8  # &B[i][j]
        movsd %xmm1, (%r8)
        
        # j++
        incl %esi
        cmpl %r12d, %esi
        jl .Lloop_j2
        
    .Lnext_i2:
        # i++
        incl %eax
        cmpl %ebx, %eax
        jl .Lloop_i2
        
    .Ldone_i2:
        popq %r15
        popq %r14
        popq %r13
        popq %r12
        popq %rbx
        popq %rbp
        ret

    .size trmm, .-trmm
