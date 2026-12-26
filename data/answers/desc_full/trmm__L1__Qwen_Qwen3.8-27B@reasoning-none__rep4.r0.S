    .text
    .globl trmm
    .type trmm, @function
trmm:
    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = alpha
    # %rcx = A (const double *)
    # %r8  = B (double *)
    
    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    
    # %rbx = m
    movq    %rdi, %rbx
    
    # %r12 = n
    movq    %rsi, %r12
    
    # Load alpha into xmm0
    # %rdx contains alpha as a double in low 64 bits
    movsd   (%rdx), %xmm0  # Wait, %rdx is the value itself? No, %rdx is a register passed as alpha.
    # Actually, alpha is passed in %rdx as a double value (the low 64 bits).
    # Let me re-check: in System V, doubles are passed in XMM registers, not GPR.
    # But the problem says "double alpha" - in C, this would be in %xmm0.
    # However, the function signature shows it as a parameter. Let me re-read.
    # 
    # Actually, for x86-64 System V calling convention, the first 8 floating-point arguments
    # are passed in XMM registers (%xmm0, %xmm1, %xmm2, %xmm3).
    # So m is in %edi, n is in %esi, alpha is in %xmm0, A is in %edx (low 32 bits) or %rcx,
    # B is in %r8.
    #
    # Wait, let me be more careful:
    # int/double args up to 8:
    # First integer args: %edi, %esi, %edx, %ecx, %r8d, %r9d
    # First float args: %xmm0, %xmm1, %xmm2, %xmm3
    # 
    # For: void trmm(long m, long n, double alpha, const double *A, double *B)
    # m (long/integer) -> %edi
    # n (long/integer) -> %esi  
    # alpha (double/float) -> %xmm0
    # A (pointer/integer) -> %edx
    # B (pointer/integer) -> %r8d
    #
    # Hmm, but the problem statement uses %rdx for alpha in my initial assumption. Let me reconsider.
    # The problem says "x86-64 Linux, System V calling convention" so I should follow that.
    
    # Let me restart with proper understanding:
    # %edi = m
    # %esi = n
    # %xmm0 = alpha
    # %edx = A (lower 32 bits of pointer, or we should use %rcx?)
    # Actually pointers are 64-bit, so they go in 64-bit registers.
    # A -> %rcx (4th integer-ish arg, after m, n, and... wait)
    
    # Integer/pointer args: m(%edi), n(%esi), A(%edx->%rcx?), B(%r8d->%r8?)
    # Float args: alpha(%xmm0)
    # 
    # The order of argument assignment:
    # 1st: m -> %edi
    # 2nd: n -> %esi
    # 3rd: alpha -> %xmm0 (first floating point)
    # 4th: A -> %edx (next integer/pointer slot)
    # 5th: B -> %ecx (next integer/pointer slot)
    #
    # Hmm, this is getting confusing. Let me just use the standard:
    # In System V AMD64:
    # - The first 6 integer arguments go in %rdi, %rsi, %rdx, %rcx, %r8, %r9
    # - The first 8 floating-point arguments go in %xmm0-%xmm7
    # - For each argument, if it's integer type it takes an integer register, if float it takes xmm
    #
    # trmm(long m, long n, double alpha, const double *A, double *B):
    # m: long -> %rdi
    # n: long -> %rsi
    # alpha: double -> %xmm0
    # A: pointer -> %rdx (3rd integer slot, since alpha went to xmm0)
    # B: pointer -> %rcx (4th integer slot)
    
    # So: %rdi=m, %rsi=n, %xmm0=alpha, %rdx=A, %rcx=B
    
    # Let me reload from these registers
    # %rbx = m
    movq    %rdi, %rbx
    
    # %r12 = n
    movq    %rsi, %r12
    
    # %r13 = A
    movq    %rdx, %r13
    
    # %r14 = B
    movq    %rcx, %r14
    
    # %xmm0 = alpha (already there)
    
    # For each row i from 0 to m-1
    #   for each column j from 0 to n-1
    #     sum = B[i][j]
    #     for k from i+1 to m-1:
    #       sum += A[k][i] * B[k][j]
    #     B[i][j] = alpha * sum
    
    # We'll loop over i
    xorl    %r15d, %r15d   # i = 0
    
.row_loop:
    cmpq    %r15, %rbx
    jge     .done           # if i >= m, done
    
    # For each column j
    xorl    %r11d, %r11d   # j = 0
    
.col_loop:
    cmpq    %r11, %r12
    jge     .next_i         # if j >= n, go to next i
    
    # Compute B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    # B[i][j] is at B + (i * n + j) * 8
    # i is in %r15, n is in %r12, j is in %r11
    
    # Compute offset for B[i][j]: (i * n + j) * 8
    # i * n
    movq    %r15, %rax
    mulq    %r12              # rax = i * n
    addq    %r11, %rax        # rax = i * n + j
    leaq    (, %rax, 8), %rax # rax = (i*n+j) * 8
    addq    %r14, %rax        # rax = &B[i][j]
    
    # Load B[i][j] into %xmm1
    movsd   (%rax), %xmm1     # xmm1 = B[i][j]
    
    # Now sum over k from i+1 to m-1
    # A[k][i] is at A + (k * m + i) * 8
    # B[k][j] is at B + (k * n + j) * 8
    
    # Initialize k = i + 1
    leaq    1(%r15), %r10     # k = i + 1
    
.summ_loop:
    cmpq    %r10, %rbx
    jge     .apply_alpha      # if k >= m, done summing
    
    # A[k][i]: offset = (k * m + i) * 8
    movq    %r10, %rax
    mulq    %rbx              # rax = k * m
    addq    %r15, %rax        # rax = k * m + i
    leaq    (, %rax, 8), %rax # rax = (k*m+i) * 8
    addq    %r13, %rax        # rax = &A[k][i]
    movsd   (%rax), %xmm2     # xmm2 = A[k][i]
    
    # B[k][j]: offset = (k * n + j) * 8
    movq    %r10, %rax
    mulq    %r12              # rax = k * n
    addq    %r11, %rax        # rax = k * n + j
    leaq    (, %rax, 8), %rax # rax = (k*n+j) * 8
    addq    %r14, %rax        # rax = &B[k][j]
    movsd   (%rax), %xmm3     # xmm3 = B[k][j]
    
    # xmm2 * xmm3, add to xmm1
    mulsd   %xmm3, %xmm2      # xmm2 = A[k][i] * B[k][j]
    addsd   %xmm2, %xmm1      # xmm1 += product
    
    # k++
    incq    %r10
    jmp     .summ_loop
    
.apply_alpha:
    # xmm1 = sum, multiply by alpha (in %xmm0)
    mulsd   %xmm0, %xmm1      # xmm1 = alpha * sum
    
    # Store back to B[i][j]
    # Recompute address for B[i][j]
    movq    %r15, %rax
    mulq    %r12              # rax = i * n
    addq    %r11, %rax        # rax = i * n + j
    leaq    (, %rax, 8), %rax # rax = (i*n+j) * 8
    addq    %r14, %rax        # rax = &B[i][j]
    movsd   %xmm1, (%rax)
    
    # j++
    incq    %r11
    jmp     .col_loop
    
.next_i:
    # i++
    incq    %r15
    jmp     .row_loop
    
.done:
    # Restore registers
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size trmm, .-trmm
