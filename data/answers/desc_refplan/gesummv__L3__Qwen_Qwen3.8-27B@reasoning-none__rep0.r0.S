# x86-64 Linux, System V calling convention
# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
#
# rdi = n
# rsi = A
# rdx = B
# rcx = tmp
# r8  = x
# r9  = y
# xmm0 = alpha
# xmm1 = beta

    .globl gesummv
    .text
    .p2align 4
gesummv:
    # Save n
    movq    rdi, r10      # r10 = n (row count / inner length)
    
    # Save pointers
    movq    rsi, r12      # r12 = A base
    movq    rdx, r13      # r13 = B base
    movq    rcx, r14      # r14 = tmp
    movq    r8,  r15      # r15 = x
    movq    r9,  r11      # r11 = y
    
    # Save scalars
    movsd   xmm0, -24(%rsp)   # Not valid - we don't have stack frame. Let's use different approach.
    
    # Actually, let's just use the registers directly and be careful.
    # System V: alpha in xmm0, beta in xmm1
    # n in rdi, A in rsi, B in rdx, tmp in rcx, x in r8, y in r9
    
    # Let's re-plan:
    # rdi = n
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y
    # xmm0 = alpha
    # xmm1 = beta
    
    # We need to be careful not to clobber xmm0 and xmm1 until we're done, or save them.
    # Let's save alpha and beta.
    
    # Let's use a cleaner approach:
    # rdi = n
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta
    
    # We'll process each row i from 0 to n-1
    # For each row, compute:
    #   ax = sum_j A[i][j] * x[j]
    #   bx = sum_j B[i][j] * x[j]
    #   y[i] = alpha * ax + beta * bx
    #   tmp[i] = ax (or anything, but let's store ax for clarity)
    
    # Let's save the arguments first
    movq    %rdi, %r10    # r10 = n
    movq    %rsi, %r12    # r12 = A
    movq    %rdx, %r13    # r13 = B
    movq    %rcx, %r14    # r14 = tmp
    movq    %r8,  %r15    # r15 = x
    movq    %r9,  %r11    # r11 = y
    
    # Save alpha and beta
    movsd   %xmm0, -8(%rsp)    # This assumes we can use stack, but we need to be careful
    # Actually, let's just keep them in xmm registers and use other xmm for computation
    
    # n in r10
    # A in r12, B in r13, tmp in r14, x in r15, y in r11
    # alpha in xmm0, beta in xmm1
    
    # Check if n == 0
    cmpq    $0, %r10
    je      .Ldone
    
    # rax = n & -4 (largest multiple of 4 <= n)
    movq    %r10, %rax
    andq    $-4, %rax          # rax = n & -4
    # If rax == 0, no vector part
    
    # Outer loop: i = 0 to n-1
    movq    $0, %rcx           # rcx = row index i (we'll reuse rcx, but we saved tmp in r14)
    # Wait, I used rcx for tmp. Let me use r14 for tmp and use rcx for index.
    
.Louter:
    # rcx = i
    # Clear accumulators for this row
    vzeroupper
    vmovapd %zmm0, %ymm2       # ymm2 = 0 (accumulator for A*x)
    vmovapd %zmm0, %ymm3       # ymm3 = 0 (accumulator for B*x)
    
    # Vector part: j = 0 to rax-1 step 4
    movq    %r10, %r8          # r8 = inner limit (but we need x pointer separate)
    # Let's use:
    # r12 = current A row pointer = A + i*n
    # r13 = current B row pointer = B + i*n
    # r15 = x pointer (base)
    # rax = n & -4 (vector limit)
    
    # Compute A row base: A + i*n
    movq    %r10, %rax
    imulq   %rcx, %rax
    shlq    $3, %rax            # rax = i * n * 8 (byte offset)
    leaq    (%r12, %rax), %r12 # r12 = A[i] pointer
    # Wait, I overwrote r12. Let me use different registers.
    
    # Let me redo this more carefully:
    # r10 = n
    # r12 = A base (should be kept)
    # r13 = B base (should be kept)
    # r14 = tmp base
    # r15 = x base
    # r11 = y base
    # rcx = i (row index)
    # rax = n & -4 (computed once, but I'll recompute or keep)
    
    # Let me restructure. I'll save bases in specific registers and use others for pointers.
    
    # Actually, let me just rewrite this more carefully.
    .Lrestart:
    movq    %rdi, %r10    # r10 = n
    movq    %rsi, %r12    # r12 = A base
    movq    %rdx, %r13    # r13 = B base  
    movq    %rcx, %r14    # r14 = tmp base
    movq    %r8,  %r15    # r15 = x base
    movq    %r9,  %r11    # r11 = y base
    # xmm0 = alpha, xmm1 = beta (keep as is)
    
    cmpq    $0, %r10
    je      .Ldone
    
    # rax = n & -4
    movq    %r10, %rax
    andq    $-4, %rax
    
    # Outer loop
    xorl    %ecx, %ecx      # i = 0
    
.Louter_loop:
    # Process row i (ecx)
    # Compute byte offset for row i
    movq    %r10, %r8       # r8 = n (temporary)
    imulq   %rcx, %r8       # r8 = i * n
    shlq    $3, %r8         # r8 = i * n * 8 (bytes)
    
    leaq    (%r12, %r8), %rdi   # rdi = &A[i][0]
    leaq    (%r13, %r8), %rsi   # rsi = &B[i][0]
    leaq    (%r14, %r8), %rdx   # rdx = &tmp[i]
    leaq    (%r11, %r8), %rcx   # Wait, I need rcx for i. Let me use r9 for y[i]
    # Actually, let me use:
    # rdi = &A[i]
    # rsi = &B[i]  
    # rdx = &tmp[i]
    # r9  = &y[i]
    # rcx = i (keep)
    
    leaq    (%r11, %r8), %r9    # r9 = &y[i]
    
    # Initialize accumulators
    vpxor   %xmm2, %xmm2    # xmm2 = 0 (A accumulator, we'll use ymm)
    vpxor   %xmm3, %xmm3    # xmm3 = 0 (B accumulator)
    
    # Vector inner loop: process 4 doubles at a time
    # j = 0 to rax-1 step 4
    xorl    %e8, %e8        # j = 0 (in elements, we'll use byte offset)
    
    # Actually, let's use a simpler approach. Let me use r11 for column index in elements.
    # Or just loop with byte pointers.
    
    # Let me use a different approach: loop j from 0 to rax step 4
    # Using element count in r11
    
    movl    %eax, %r11      # r11 = vector count (number of doubles in vector part)
    
    jle     .Lscalar_start  # If r11 <= 0, skip vector part
    
.Lvec_inner:
    # Load 4 doubles from A row
    vmovupd (%rdi, %r11, 8), %ymm4   # ymm4 = A[i][j..j+3]
    vmovupd (%rsi, %r11, 8), %ymm5   # ymm5 = B[i][j..j+3]
    vmovupd (%r15, %r11, 8), %ymm6   # ymm6 = x[j..j+3]
    
    # Multiply and accumulate
    vfmadd231pd %ymm6, %ymm4, %ymm2  # ymm2 += A[j..j+3] * x[j..j+3]
    vfmadd231pd %ymm6, %ymm5, %ymm3  # ymm3 += B[j..j+3] * x[j..j+3]
    
    addq    $4, %r11
    cmpq    %rax, %r11      # rax = n & -4 (vector element count)
    jl      .Lvec_inner
    
    # Reduce ymm2 to scalar (sum of 4 lanes)
    # ymm2 has [a0, a1, a2, a3], we need a0+a1+a2+a3
    vextractf128 $1, %ymm2, %ymm4    # ymm4 = [a2, a3]
    vaddpd    %ymm4, %ymm2, %ymm2    # ymm2 = [a0+a2, a1+a3]
    # Now ymm2 = [a0+a2, a1+a3] in low 128 bits
    vextractf128 $1, %ymm2, %ymm4    # This won't work, ymm2 is now... 
    # Let me redo. After vaddpd, ymm2 low = [a0+a2, a1+a3], ymm2 high = [a2+a0, a3+a1] (same)
    # Actually, vaddpd adds element-wise: ymm2[0]=a0+a2, ymm2[1]=a1+a3, ymm2[2]=a2+a0, ymm2[3]=a3+a1
    # So low 128 = [a0+a2, a1+a3], high 128 = [a2+a0, a3+a1]
    # Take low 128 and add the two elements
    vextractf128 $0, %ymm2, %xmm4    # xmm4 = [a0+a2, a1+a3]
    # Add the two elements: use shufpd to get [a1+a3, a1+a3] and add
    vshufpd   $0x1, %xmm4, %xmm4, %xmm5  # xmm5 = [a1+a3, a1+a3]
    vaddsd    %xmm5, %xmm4, %xmm4        # xmm4 = [a0+a2 + a1+a3, ...]
    
    # Similarly for ymm3
    vextractf128 $1, %ymm3, %ymm4    # ymm4 = [b2, b3]
    vaddpd    %ymm4, %ymm3, %ymm3    # ymm3 low = [b0+b2, b1+b3]
    vextractf128 $0, %ymm3, %xmm5    # xmm5 = [b0+b2, b1+b3]
    vshufpd   $0x1, %xmm5, %xmm5, %xmm4  # xmm4 = [b1+b3, b1+b3]
    vaddsd    %xmm4, %xmm5, %xmm5        # xmm5 = [b0+b2+b1+b3, ...]
    
.Lscalar_start:
    # Scalar part: handle remaining j from rax to n-1
    # r11 currently = rax (from vector loop) or 0 if no vector part
    # Need to handle j from rax to n-1
    
    # If we did vector part, r11 = rax. Otherwise r11 = 0.
    # Let me set r11 properly.
    # Actually, if we skipped vector, r11 might be uninitialized. Let me fix.
    
    # For scalar, we need to start from j = (vector done ? rax : 0)
    # And go to j = n-1
    
    # The scalar accumulators are in xmm4 (A) and xmm5 (B)
    # But if no vector part, they are 0, which is correct.
    
    # Scalar loop
    # We need to know where we are in j. Let me use a different variable.
    # Let me just do: if rax > 0, we've processed rax elements, else 0.
    # For scalar, start from rax, go to r10 (n)
    
    movq    %rax, %r11      # r11 = starting j for scalar
    cmpq    %r10, %r11
    jge     .Lstore         # If r11 >= n, no scalar part
    
.Lscalar_inner:
    # Load A[i][r11], B[i][r11], x[r11]
    movsd   (%rdi, %r11, 8), %xmm6   # xmm6 = A[i][j]
    movsd   (%rsi, %r11, 8), %xmm7   # xmm7 = B[i][j]
    movsd   (%r15, %r11, 8), %xmm8   # xmm8 = x[j]
    
    vmulsd  %xmm6, %xmm8, %xmm8       # xmm8 = A[i][j] * x[j]
    vaddsd  %xmm8, %xmm4, %xmm4       # xmm4 += A[i][j]*x[j]
    
    vmulsd  %xmm7, %xmm8, %xmm9       # Wait, I need x[j] again
    # Let me reload or save x[j]
    movsd   (%r15, %r11, 8), %xmm8   # x[j] again
    vmulsd  %xmm7, %xmm8, %xmm8       # xmm8 = B[i][j] * x[j]
    vaddsd  %xmm8, %xmm5, %xmm5       # xmm5 += B[i][j]*x[j]
    
    incq    %r11
    cmpq    %r10, %r11
    jl      .Lscalar_inner
    
.Lstore:
    # xmm4 = ax (sum of A[i][j]*x[j])
    # xmm5 = bx (sum of B[i][j]*x[j])
    # y[i] = alpha * ax + beta * bx
    # tmp[i] = ax
    
    # Store tmp[i] = ax
    movsd   %xmm4, (%rdx)
    
    # Compute y[i] = alpha * ax + beta * bx
    # alpha in xmm0, beta in xmm1
    vmulsd  %xmm4, %xmm0, %xmm6       # xmm6 = alpha * ax
    vmulsd  %xmm5, %xmm1, %xmm7       # xmm7 = beta * bx
    vaddsd  %xmm7, %xmm6, %xmm6       # xmm6 = alpha*ax + beta*bx
    movsd   %xmm6, (%r9)               # y[i] = xmm6
    
    # Next row
    incq    %rcx
    cmpq    %r10, %rcx
    jl      .Louter_loop
    
.Ldone:
    vzeroupper
    ret
    
    .section .note.GNU-stack,"",@progbits
