    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, 
#           double *C, const double *A)
#
# Arguments (System V):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A

syrk:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Save arguments
    mov    %rdi, %r8          # r8 = n
    mov    %rsi, %r9          # r9 = m
    mov    %rdx, %r10         # r10 = C
    mov    %rcx, %r11         # r11 = A
    movsd  %xmm0, %xmm0       # keep alpha in xmm0
    movsd  %xmm1, %xmm1       # keep beta in xmm1

    # For performance, check if n is small enough for vectorized row computation
    # We'll use a simple loop structure for clarity.
    
    # r12 = i (row index)
    xor    %r12, %r12         # i = 0
    
.Li_loop:
    cmp    %r8, %r12
    jge    .Ldone             # if i >= n, done
    # r13 = j (column index)
    xor    %r13, %r13         # j = 0
    
.Lj_loop:
    cmp    %r12, %r13
    jg     .Lnext_i           # if j > i, skip (upper triangle)
    
    # Compute C[i*n + j] = beta*C[i*n + j] + alpha * sum_{k=0}^{m-1} A[i*m + k] * A[j*m + k]
    
    # Load beta*C[i*n + j] into xmm2
    mov    %r12, %rax         # rax = i
    imul   %r8, %rax          # rax = i*n
    add    %r13, %rax         # rax = i*n + j
    lea    (%r10,%rax,8), %rbx # rbx = &C[i*n + j]
    movsd  (%rbx), %xmm2      # xmm2 = C[i*n + j]
    mulsd  %xmm1, %xmm2       # xmm2 = beta*C
    # We'll accumulate alpha*sum in xmm3
    xorpd  %xmm3, %xmm3       # sum = 0
    
    # k loop: for k = 0 to m-1
    xor    %r14, %r14         # k = 0
.Lk_loop:
    cmp    %r9, %r14
    jge    .Lsum_done
    # Load A[i*m + k]
    mov    %r12, %rax
    imul   %r9, %rax          # rax = i*m
    add    %r14, %rax         # rax = i*m + k
    lea    (%r11,%rax,8), %rcx # rcx = &A[i*m + k]
    movsd  (%rcx), %xmm4      # xmm4 = A[i*m + k]
    
    # Load A[j*m + k]
    mov    %r13, %rax
    imul   %r9, %rax          # rax = j*m
    add    %r14, %rax         # rax = j*m + k
    lea    (%r11,%rax,8), %rcx # rcx = &A[j*m + k]
    movsd  (%rcx), %xmm5      # xmm5 = A[j*m + k]
    
    # Multiply and accumulate
    mulsd  %xmm5, %xmm4       # xmm4 = A[i*m + k] * A[j*m + k]
    addsd  %xmm4, %xmm3       # sum += product
    
    inc    %r14
    jmp    .Lk_loop
    
.Lsum_done:
    # xmm3 = sum, now scale by alpha and add to beta*C
    mulsd  %xmm0, %xmm3       # sum *= alpha
    addsd  %xmm3, %xmm2       # xmm2 = beta*C + alpha*sum
    movsd  %xmm2, (%rbx)      # store back to C[i*n + j]
    
.Lnext_j:
    inc    %r13
    jmp    .Lj_loop
    
.Lnext_i:
    inc    %r12
    jmp    .Li_loop
    
.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    
.size syrk, .-syrk
