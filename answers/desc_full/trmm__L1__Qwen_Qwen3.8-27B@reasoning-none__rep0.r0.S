.text
.globl trmm
.type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# System V x86-64 calling convention:
#   rdi = m
#   rsi = n
#   rdx = alpha
#   rcx = A
#   r8  = B
#
# We use callee-saved registers as needed.
# Let's save all callee-saved registers we use.

trmm:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    movq    %rsp, %rbp
    
    # Arguments:
    # m = %rdi
    # n = %rsi
    # alpha = %rdx (double in memory? No, in System V, doubles are passed in SSE registers!)
    # Actually, in System V x86-64, floating point arguments are passed in SSE registers.
    # The first 8 floating point arguments go in xmm0-xmm7.
    # So alpha should be in %xmm0, not %rdx.
    
    # Let me re-check: the function signature is:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # m -> rdi
    # n -> rsi  
    # alpha -> xmm0
    # A -> rdx (4th integer arg, but since alpha is fp, the integer args shift)
    # Wait, let me be careful. In System V ABI:
    # Integer/pointer args go in rdi, rsi, rdx, rcx, r8, r9 in order.
    # FP args go in xmm0, xmm1, ... in order, interleaved with the counting.
    # Actually, the ABI says: for each argument, if it's an integer/pointer type, it's counted in the integer argument slot. If it's an FP type, it's counted in the FP argument slot. They are independent.
    # So:
    # m (long) -> rdi (1st integer arg)
    # n (long) -> rsi (2nd integer arg)
    # alpha (double) -> xmm0 (1st FP arg)
    # A (ptr) -> rdx (3rd integer arg)
    # B (ptr) -> rcx (4th integer arg)
    
    # Let me reload the arguments correctly:
    # m = %rdi
    # n = %rsi
    # alpha = %xmm0
    # A = %rdx
    # B = %rcx
    
    # Let's save what we need. I'll use:
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = B
    # rbx = i (row index)
    # We'll use rax, rcx, rdx, rdi, rsi as temp.
    
    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B
    
    # alpha is in xmm0, let's save it
    movsd   %xmm0, (%rsp)   # save alpha on stack
    
    # Check if m == 0 or n == 0, if so, return immediately
    testq   %r12, %r12
    jz      .Ldone
    testq   %r13, %r13
    jz      .Ldone
    
    # We iterate over rows i from 0 to m-1 (in increasing order)
    # For each row i, for each column j from 0 to n-1:
    #   B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
    
    # Let's set up the outer loop for i.
    xorq    %rbx, %rbx      # i = 0
    
.Louter_loop:
    # Check if i >= m
    cmpq    %r12, %rbx
    jge     .Ldone
    
    # For this row i, we need to compute for each column j.
    # Let's process all columns j for this row i.
    # For each j: B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
    
    # Let me think about this differently. For a fixed i and j, we need:
    # sum = 0
    # for k = i+1 to m-1:
    #   sum += A[k][i] * B[k][j]
    # B[i][j] += alpha * sum
    # i.e., B[i][j] = alpha * (B[i][j] + sum) = alpha * B[i][j] + alpha * sum
    
    # So B[i][j] is first multiplied by alpha, then alpha*sum is added.
    
    # Let's iterate j from 0 to n-1.
    xorq    %r12, %r12      # We'll use r12 as j? No, r12 is m. Let me use another register.
    
    # Actually, let me use:
    # r12 = m (keep)
    # r13 = n (keep)
    # r14 = A (keep)
    # r15 = B (keep)
    # rbx = i
    # rax = j (column index)
    # rcx = k (row index for inner loop)
    # rdx = temp pointer arithmetic
    
    xorq    %rax, %rax      # j = 0
    
.Lmid_loop:
    # Check if j >= n
    cmpq    %r13, %rax
    jge     .Lnext_i
    
    # Now compute for B[i][j]
    # B[i][j] is at B + i*n + j
    # sum = 0.0
    xorps   %xmm1, %xmm1    # sum = 0 (use xmm1 for sum, but we need doubles)
    # Actually, let's use xmm1 as double accumulator
    
    # We need to sum over k from i+1 to m-1
    # If i+1 >= m, the sum is 0
    # Let's check: if i == m-1, no k values, sum = 0
    
    movq    %rbx, %rcx      # rcx = i, we'll use it as k counter
    addq    $1, %rcx        # k = i + 1
    
    # Check if k >= m, if so, skip the inner loop
    cmpq    %r12, %rcx
    jge     .Lno_inner_sum
    
.Linner_loop:
    # Check if k >= m
    cmpq    %r12, %rcx
    jge     .Lend_inner
    
    # Compute A[k][i]: A is m x m, row-major, so A[k][i] is at A + k*m + i
    # Compute B[k][j]: B is m x n, row-major, so B[k][j] is at B + k*n + j
    
    # We need: A[k][i] * B[k][j]
    
    # A[k][i] address: r14 + k*m + i = r14 + rcx*r12 + rbx
    # B[k][j] address: r15 + k*n + j = r15 + rcx*r13 + rax
    
    # Let's compute these addresses.
    # temp1 = A + k*m + i
    # temp2 = B + k*n + j
    
    # We'll use rdx and rdi for temporary address computation, but we need to be careful.
    # Actually, let me just compute the indices and use them.
    
    # index_A = k * m + i
    # index_B = k * n + j
    
    # Let me use imul to compute k*m and k*n
    
    # Save current rax (j) since we might clobber it... actually rax is j, let's save it
    # Actually, let me restructure. I'll use:
    # rdx for k*m
    # rdi for k*n (but rdi was m... we saved m in r12)
    
    # Let me just compute:
    # addr_A = r14 + rcx * r12 + rbx
    # addr_B = r15 + rcx * r13 + rax
    
    # Use temp registers
    # Let's use %rsi as a temp? No, %rsi is n... we saved n in r13.
    # Hmm, the original arguments: rsi was n, but we moved it to r13. So rsi is free? 
    # Actually no, in System V, the caller's registers might be clobbered. Since we're in the function, we can use rsi as temp if we save/restore... but we didn't save rsi. 
    # Wait, rsi is a caller-saved register, so we can clobber it. Let me just use it.
    
    # Compute k * m
    movq    %rcx, %rsi
    imulq   %r12, %rsi      # rsi = k * m
    addq    %rbx, %rsi      # rsi = k*m + i = index_A
    leaq    (%r14, %rsi, 8), %rdx   # rdx = &A[k][i]
    
    # Compute k * n
    movq    %rcx, %rsi
    imulq   %r13, %rsi      # rsi = k * n
    addq    %rax, %rsi      # rsi = k*n + j = index_B
    leaq    (%r15, %rsi, 8), %rcx   # Wait, rcx is our k counter! Let me use a different register.
    
    # Oops, let me use rdi for the B address
    leaq    (%r15, %rsi, 8), %rdi   # rdi = &B[k][j]
    
    # Now load and multiply
    movsd   (%rdx), %xmm2    # xmm2 = A[k][i]
    movsd   (%rdi), %xmm3    # xmm3 = B[k][j]
    mulpd   %xmm2, %xmm3     # Wait, mulpd multiplies two doubles in the register. Let me use mulsd.
    # Actually, for two doubles: movsd A to xmm2, movsd B to xmm3, mulsd xmm2, xmm3 gives xmm3 = B * A
    mulsd   %xmm2, %xmm3     # xmm3 = B[k][j] * A[k][i]
    addsd   %xmm3, %xmm1     # xmm1 += A[k][i] * B[k][j]
    
    # Next k
    addq    $1, %rcx
    jmp     .Linner_loop
    
.Lend_inner:
    # Now xmm1 = sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    
.Lno_inner_sum:
    # Now compute: B[i][j] = alpha * (B[i][j] + sum)
    # B[i][j] is at B + i*n + j
    
    # index_Bij = i * n + j = rbx * r13 + rax
    movq    %rbx, %rsi
    imulq   %r13, %rsi      # rsi = i * n
    addq    %rax, %rsi      # rsi = i*n + j
    leaq    (%r15, %rsi, 8), %rdx   # rdx = &B[i][j]
    
    # Load B[i][j]
    movsd   (%rdx), %xmm2    # xmm2 = B[i][j]
    addsd   %xmm1, %xmm2     # xmm2 = B[i][j] + sum
    movsd   (%rsp), %xmm3    # xmm3 = alpha
    mulsd   %xmm3, %xmm2     # xmm2 = alpha * (B[i][j] + sum)
    movsd   %xmm2, (%rdx)    # Store back
    
    # Next j
    addq    $1, %rax
    jmp     .Lmid_loop
    
.Lnext_i:
    # Next i
    addq    $1, %rbx
    jmp     .Louter_loop
    
.Ldone:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size trmm, .-trmm
