.text
.globl trmm
.type trmm, @function

trmm:
    # Arguments:
    # %rdi = m
    # %rsi = n
    # %edx = alpha (in xmm0? No, System V: 8-byte args in registers, but double goes in xmm)
    # Actually, for System V on x86-64 Linux:
    # Integer/pointer args: %rdi, %rsi, %rdx, %rcx, %r8, %r9
    # Floating-point args: %xmm0, %xmm1, ...
    # So:
    # %rdi = m
    # %rsi = n
    # %edx (or %rdx) - wait, alpha is a double, so it's in %xmm0
    # %rcx = A
    # %r8  = B
    
    # Let's be careful. The prototype is:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # 
    # System V AMD64 ABI:
    # m -> %rdi
    # n -> %rsi
    # alpha -> %xmm0 (first floating point arg)
    # A -> %rdx (first integer/pointer arg after m,n, since alpha is FP)
    # B -> %rcx (second integer/pointer arg after A)
    
    # Wait, the ABI says: integer args go in rdi, rsi, rdx, rcx, r8, r9.
    # FP args go in xmm0, xmm1, xmm2, ...
    # They are allocated independently.
    # So m=rdi, n=rsi, A=rdx, B=rcx, alpha=xmm0.
    
    # Let me verify: 
    # arg1: m (long) -> %rdi
    # arg2: n (long) -> %rsi
    # arg3: alpha (double) -> %xmm0
    # arg4: A (const double*) -> %rdx
    # arg5: B (double*) -> %rcx
    
    # Save callee-saved registers we might use
    # We'll use: r10, r11, r12, r13, r14 for indices
    # rax, rbx, rcx, rdx are caller-saved, but rcx and rdx hold our args.
    # Let's save A and B, m, n, alpha first.
    
    movq    %rcx, %r12          # r12 = B
    movq    %rdx, %r13          # r13 = A
    movq    %rsi, %r14          # r14 = n
    movq    %rdi, %r15          # r15 = m
    # alpha is in xmm0, let's keep it in a callee-saved xmm or reload
    # x86-64 has callee-saved xmm12-15
    movsd   %xmm0, %xmm15       # xmm15 = alpha
    
    # r15 = m, r14 = n
    # r13 = A, r12 = B
    
    # We need:
    # for i in 0..m-1:
    #   for j in 0..n-1:
    #     sum = 0
    #     for k in i+1..m-1:
    #       sum += A[k*m + i] * B[k*n + j]
    #     B[i*n + j] = alpha * (B[i*n + j] + sum)
    
    # Let's use:
    # r10 = i (row index for outer loop)
    # r11 = j (column index for B)
    # rax = k (row index for inner sum loop)
    # rbx = temporary
    
    # Pointers:
    # A[k][i] = A + k*m + i
    # B[k][j] = B + k*n + j
    # B[i][j] = B + i*n + j
    
    # Let's set up outer loop
    xorl    %r10d, %r10d        # i = 0
    
.Louter:
    # Check i < m
    cmpq    %r15, %r10
    jge     .Ldone_outer
    
    # Initialize j loop
    xorl    %r11d, %r11d        # j = 0
    
.Linner_j:
    # Check j < n
    cmpq    %r14, %r11
    jge     .Lnext_i
    
    # Compute sum for B[i][j]
    # sum = sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    
    # Start k = i+1
    addq    %r10, %rax          # Wait, let's set k properly
    leaq    1(%r10), %rax       # rax = k = i+1
    
    # We'll accumulate sum in xmm0 (will be overwritten, that's fine)
    xorpd   %xmm0, %xmm0        # sum = 0.0
    
.Linner_k:
    # Check k < m
    cmpq    %r15, %rax
    jge     .Lapply             # if k >= m, we're done with the sum
    
    # Load A[k][i]: A + k*m + i
    # addr = r13 + rax*r15 + r10
    leaq    (%r10, 1), %rbx     # temporary, not great
    # Better: use imul
    movq    %r15, %rdx
    imulq   %rax, %rdx          # rdx = k * m
    addq    %r10, %rdx          # rdx = k*m + i
    addq    %r13, %rdx          # rdx = &A[k][i]
    movsd   (%rdx), %xmm1       # xmm1 = A[k][i]
    
    # Load B[k][j]: B + k*n + j
    movq    %r14, %rcx
    imulq   %rax, %rcx          # rcx = k * n
    addq    %r11, %rcx          # rcx = k*n + j
    addq    %r12, %rcx          # rcx = &B[k][j]
    movsd   (%rcx), %xmm2       # xmm2 = B[k][j]
    
    # sum += A[k][i] * B[k][j]
    mulsd   %xmm2, %xmm1        # xmm1 = A[k][i] * B[k][j]
    addsd   %xmm1, %xmm0        # xmm0 = sum + product
    
    # k++
    addq    $1, %rax
    jmp     .Linner_k
    
.Lapply:
    # xmm0 = sum
    # Now compute B[i][j] = alpha * (B[i][j] + sum)
    # Load B[i][j] = B + i*n + j
    movq    %r14, %rcx
    imulq   %r10, %rcx          # rcx = i * n
    addq    %r11, %rcx          # rcx = i*n + j
    addq    %r12, %rcx          # rcx = &B[i][j]
    movsd   (%rcx), %xmm1       # xmm1 = B[i][j]
    
    # xmm1 = B[i][j] + sum
    addsd   %xmm0, %xmm1        # xmm1 = B[i][j] + sum
    
    # xmm1 = alpha * (B[i][j] + sum)
    mulsd   %xmm15, %xmm1       # xmm1 = alpha * (B[i][j] + sum)
    
    # Store back to B[i][j]
    movsd   %xmm1, (%rcx)
    
    # j++
    addq    $1, %r11
    jmp     .Linner_j
    
.Lnext_i:
    # i++
    addq    $1, %r10
    jmp     .Louter
    
.Ldone_outer:
    ret

.size trmm, .-trmm
