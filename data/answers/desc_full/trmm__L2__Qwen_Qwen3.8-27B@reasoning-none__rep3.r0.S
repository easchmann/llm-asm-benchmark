# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes: B = alpha * A^T * B
# A is m x m unit lower triangular (row-major). Diagonal = 1 (not stored, taken as 1).
# B is m x n (row-major). A and B do not overlap.
#
# Algorithm:
#   (A^T B)(i,j) = sum_{k>=i} A(k,i) * B(k,j)   where A(k,i) is 1 if k==i
#   B(i,j) = alpha * sum_{k=i}^{m-1} A[k*m + i] * B[k*n + j]
#   (Note: A[k*m+i] for k==i is on diagonal, value = 1; for k>i it's the stored entry)
#
# System V calling convention:
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A
#   rcx = B
#
# We'll use 128-bit SSE (or wider) loads/stores for efficiency.
# Use a double loop: for i in 0..m-1, for j in 0..n-1, compute row i of result.
# But that's inefficient. Better: iterate over rows k from m-1 down to 0? 
#
# Actually, B_new(i,j) = alpha * sum_{k=i}^{m-1} A(k,i) * B_old(k,j)
#
# Since A is unit lower triangular, A(k,i) = 1 if k==i, A(k,i) if k>i, 0 if k<i.
# So B_new(i,j) = alpha * ( B_old(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B_old(k,j) )
#
# We need to be careful: B is overwritten in-place. If we process i from 0 upward,
# when computing B(i,j), we need B_old(k,j) for k>=i. If we haven't overwritten
# rows k>i yet, we're fine. So process i from 0 to m-1 in order? No wait:
# B_new(i,j) uses B_old(k,j) for k from i to m-1. If we process i=0 first,
# we need all rows B_old(0..m-1, j). Then i=1 needs B_old(1..m-1, j), etc.
# So we should process i from m-1 down to 0? No, that's wrong too.
#
# Let's think again. B_new(0,j) = alpha*(B_old(0,j) + A(1,0)*B_old(1,j) + ... + A(m-1,0)*B_old(m-1,j))
# B_new(1,j) = alpha*(B_old(1,j) + A(2,1)*B_old(2,j) + ... + A(m-1,1)*B_old(m-1,j))
#
# If we compute B_new(0,j) first, we overwrite B(0,j). But B(0,j) is not needed
# for any other B_new(i,j) for i>0 since those only use B_old(k,j) for k>=i>=1.
# So B(0,j) is not used after computing B_new(0,j). Good.
# If we compute B_new(1,j) next, we need B_old(1,j) which hasn't been overwritten yet. Good.
# So processing i from 0 to m-1 works because B(i,j) is only needed for computing
# B_new(i',j) where i' <= i, and we've already computed those. Wait no:
# B_new(i',j) for i' < i uses B_old(i,j) (when k=i in the sum). 
# B_new(0,j) uses B_old(i,j) for all i>=0.
# B_new(1,j) uses B_old(i,j) for all i>=1.
# So B_old(0,j) is only used by B_new(0,j).
# B_old(1,j) is used by B_new(0,j) and B_new(1,j).
# So if we compute B_new(0,j) first, then B_old(1,j) is still intact for B_new(1,j).
# Yes, processing i from 0 to m-1 is correct.
#
# For each i:
#   For each j:
#     sum = B[i*n + j]   (the diagonal term, A(i,i)=1)
#     For k = i+1 to m-1:
#       sum += A[k*m + i] * B[k*n + j]
#     B[i*n + j] = alpha * sum
#
# But B[i*n+j] on the RHS is B_old, and we're about to overwrite it. We need to
# use the original value. Since we read it before overwriting, that's fine within
# the inner j loop for a fixed i, because different j's don't interfere.
#
# Actually wait: within a fixed i, for different j, we read B[k*n+j] for various k.
# These are all different columns, so no conflict. And we write B[i*n+j] which is
# a different location than what we're reading (unless k==i, but we read it first).
# So in-place is fine.

    .text
    .globl trmm
    .type trmm, @function

trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    # Save caller-saved registers we might clobber
    # We'll use: r8-r11 for loop counters/indices, xmm0 = alpha (keep it)
    
    # Check if m == 0 or n == 0 (but problem says at least 1)
    # Still, handle gracefully.
    
    test $1, %rdi
    jz .done
    test $1, %rsi
    jz .done
    
    # alpha is in xmm0. We'll keep it in a register.
    # Actually, let's move alpha to a dedicated xmm register and preserve it.
    # We'll use xmm0 for alpha throughout.
    
    # We'll implement with nested loops.
    # Outer loop: i from 0 to m-1
    # Middle loop: j from 0 to n-1  
    # Inner loop: k from i+1 to m-1 (accumulate)
    
    # To make this more efficient, let's restructure.
    # For a fixed i, we compute a row of B_new.
    # sum[j] = B[i*n + j] for all j
    # Then for k = i+1 to m-1:
    #   factor = A[k*m + i]
    #   for j = 0 to n-1:
    #     sum[j] += factor * B[k*n + j]
    # Then:
    #   for j = 0 to n-1:
    #     B[i*n + j] = alpha * sum[j]
    
    # But we can't easily keep sum[] in registers since n is runtime.
    # We'll do it element by element, or use a temporary approach.
    
    # Simpler: triple nested loop as described.
    
    # Let's use:
    # r8 = i (outer)
    # r9 = j (middle)  
    # r10 = k (inner)
    # r11 = i*n (row offset for B)
    
    # Actually, let's think about this more carefully. The inner loop is expensive.
    # For efficiency, let's try to use wider vectors.
    
    # Let me just write a clear implementation first, then optimize.
    
    # Save registers we'll clobber
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = m (preserve)
    # r13 = n (preserve)
    # r14 = A pointer
    # r15 = B pointer
    mov %rdi, %r12    # r12 = m
    mov %rsi, %r13    # r13 = n
    mov %rdx, %r14    # r14 = A
    mov %rcx, %r15    # r15 = B
    
    # alpha is in xmm0, keep it there
    
    # Outer loop: i from 0 to m-1
    xor %r8, %r8      # i = 0
.loop_i:
    # Check i < m
    cmp %r12, %r8
    jge .done
    
    # Compute base offset for row i of B: i*n
    mov %r8, %r9
    imul %r13, %r9    # r9 = i * n
    
    # For each j in 0..n-1:
    #   sum = B[r9 + j]
    #   for k = i+1 to m-1:
    #     sum += A[k*m + i] * B[k*n + j]
    #   B[r9 + j] = alpha * sum
    
    # j loop
    xor %r9, %r9      # j = 0
.loop_j:
    cmp %r13, %r9
    jge .next_i
    
    # Compute B offset for (i, j)
    mov %r8, %rax
    imul %r13, %rax   # rax = i*n
    add %r9, %rax     # rax = i*n + j
    
    # sum = B[i*n + j]
    movsd 0(%r15,%rax,1), %xmm1
    
    # k loop: k from i+1 to m-1
    mov %r8, %r10
    inc %r10          # k = i+1
.loop_k:
    cmp %r12, %r10
    jge .finish_k
    
    # factor = A[k*m + i]
    mov %r10, %rax
    imul %r12, %rax   # rax = k*m
    add %r8, %rax     # rax = k*m + i
    movsd 0(%r14,%rax,1), %xmm2
    
    # bval = B[k*n + j]
    mov %r10, %rax
    imul %r13, %rax   # rax = k*n
    add %r9, %rax     # rax = k*n + j
    movsd 0(%r15,%rax,1), %xmm3
    
    # sum += factor * bval
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r10
    jmp .loop_k
.finish_k:
    # B[i*n + j] = alpha * sum
    mulsd %xmm0, %xmm1
    movsd %xmm1, 0(%r15,%rax,1)
    
    inc %r9
    jmp .loop_j
.next_i:
    inc %r8
    jmp .loop_i

.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size trmm, .-trmm
