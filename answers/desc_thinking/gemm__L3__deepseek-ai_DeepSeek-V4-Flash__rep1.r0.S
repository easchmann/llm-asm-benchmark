.globl gemm
.text

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta, rcx = C, r8 = A, r9 = B

gemm:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $0x38, %rsp
    
    # Save arguments and constants
    mov    %rdi, %r12          # ni
    mov    %rsi, %r13          # nj
    mov    %rdx, %r14          # nk
    mov    %rcx, %r15          # C pointer
    mov    %r8, %rbx           # A pointer
    
    # Store alpha and beta
    movsd  %xmm0, 0x20(%rsp)
    movsd  %xmm1, 0x28(%rsp)
    
    # Precompute row/column stride values
    # C stride = nj, A stride = nk, B stride = nj
    imul   %r13, %r13, %r10    # r10 = nj*nj (for scaling B pointer)
    imul   %r14, %r14, %r11    # r11 = nk*nk (for scaling A pointer)
    
    # Loop over i (rows of C and A)
    xor    %rax, %rax          # i = 0
.Li_loop:
    cmp    %r12, %rax
    jge    .Ldone
    
    # Compute row offset for C and A
    imul   %r13, %rax, %rcx    # i*nj
    imul   %r14, %rax, %rdx    # i*nk
    
    # Save pointers for this row
    mov    %rax, 0x10(%rsp)    # save i
    mov    %rcx, 0x18(%rsp)    # save i*nj
    mov    %rdx, 0x30(%rsp)    # save i*nk
    
    # Loop over j (columns of C and B)
    xor    %r8, %r8            # j = 0
.Lj_loop:
    cmp    %r13, %r8
    jge    .Lnext_i
    
    # Load C[i][j]
    mov    0x18(%rsp), %rcx    # i*nj
    add    %r8, %rcx           # i*nj + j
    lea    (%r15,%rcx,8), %r9  # &C[i*nj+j]
    
    # Load alpha * sum + beta * C[i][j]
    vmovsd (%r9), %xmm2         # c_val
    vmovsd 0x28(%rsp), %xmm3    # beta
    vmulsd %xmm3, %xmm2, %xmm2  # beta * c
    vmovsd 0x20(%rsp), %xmm3    # alpha
    vmovsd %xmm2, %xmm0         # temp: beta*c
    
    # Compute dot product: sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    xor    %rax, %rax          # k = 0
    vxorpd %xmm4, %xmm4, %xmm4 # sum = 0
    
    # Load pointers for A row and B column
    mov    0x30(%rsp), %rbx    # i*nk
    lea    (%r8), %rcx         # j
    # For each k, A[i][k] = A[(i*nk + k)], B[k][j] = B[(k*nj + j)]
    
.Lk_loop:
    cmp    %r14, %rax
    jge    .Lk_done
    
    # Load A[i][k]
    mov    %rbx, %rdx
    add    %rax, %rdx          # i*nk + k
    lea    (%r8,%rax,1), %rsi  # (k*nj + j) using nj=1?? wait, this is wrong.
    
    # Correct: B[k][j] = B[(k*nj + j)].  nj = r13.
    imul   %r13, %rax, %rdi    # k*nj
    add    %r8, %rdi           # k*nj + j
    lea    (%r9,%rdi,8), %rsi  # &B[k*nj+j]
    
    # A[i][k]
    lea    (%rbx,%rax,8), %rdx # &A[(i*nk+k)]
    
    vmovsd (%rdx), %xmm5        # a_val
    vmovsd (%rsi), %xmm6        # b_val
    vmulsd %xmm5, %xmm6, %xmm7  # a*b
    vaddsd %xmm7, %xmm4, %xmm4  # sum += a*b
    
    inc    %rax
    jmp    .Lk_loop
    
.Lk_done:
    # Now compute: c_new = alpha*sum + beta*c_old
    vmovsd 0x20(%rsp), %xmm3    # alpha
    vmulsd %xmm3, %xmm4, %xmm4  # alpha * sum
    vaddsd %xmm0, %xmm4, %xmm4  # alpha*sum + beta*c
    vmovsd %xmm4, (%r9)         # store C[i][j]
    
    inc    %r8
    jmp    .Lj_loop
    
.Lnext_i:
    inc    %rax
    mov    0x10(%rsp), %rax     # restore i
    inc    %rax
    jmp    .Li_loop
    
.Ldone:
    add    $0x38, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
