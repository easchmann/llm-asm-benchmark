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
    sub    $0x28, %rsp

    # Save arguments
    mov    %rdi, %r12          # ni
    mov    %rsi, %r13          # nj
    mov    %rdx, %r14          # nk
    mov    %rcx, %r15          # C pointer
    mov    %r8, %rbx           # A pointer
    # r9 remains B pointer (but we'll need to keep it safe)

    # Store alpha and beta
    movsd  %xmm0, 0x20(%rsp)
    movsd  %xmm1, 0x28(%rsp)

    # Loop over i (rows of C and A)
    xor    %rax, %rax          # i = 0
.Li_loop:
    cmp    %r12, %rax
    jge    .Ldone

    # Compute row offsets for C and A
    imul   %r13, %rax, %rcx    # i*nj
    imul   %r14, %rax, %rdx    # i*nk

    # Save i and row offsets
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

    # Load beta * C[i][j] into xmm0
    vmovsd (%r9), %xmm0
    vmovsd 0x28(%rsp), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0

    # Compute dot product: sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    xor    %rax, %rax          # k = 0
    vxorpd %xmm4, %xmm4, %xmm4 # sum = 0

    # Load row offset for A
    mov    0x30(%rsp), %rbx    # i*nk
    # B column offset = j

.Lk_loop:
    cmp    %r14, %rax
    jge    .Lk_done

    # Load A[i][k]
    mov    %rbx, %rdx
    add    %rax, %rdx          # i*nk + k
    lea    (%rcx,%rdx,8), %rsi # &A[(i*nk+k)]   (rcx is now free, we'll use it for B)

    vmovsd (%rsi), %xmm5       # a_val

    # Compute B[k][j] = B[(k*nj + j)]
    imul   %r13, %rax, %rdi    # k*nj
    add    %r8, %rdi           # k*nj + j
    lea    (%r9,%rdi,8), %rsi  # &B[k*nj+j]  (r9 still holds B pointer)

    vmovsd (%rsi), %xmm6       # b_val

    vmulsd %xmm5, %xmm6, %xmm7
    vaddsd %xmm7, %xmm4, %xmm4 # sum += a*b

    inc    %rax
    jmp    .Lk_loop

.Lk_done:
    # Load alpha and compute alpha*sum + beta*c
    vmovsd 0x20(%rsp), %xmm3   # alpha
    vmulsd %xmm3, %xmm4, %xmm4 # alpha * sum
    vaddsd %xmm0, %xmm4, %xmm4 # alpha*sum + beta*c
    vmovsd %xmm4, (%r9)        # store C[i][j]   (r9 still points to C[i][j])

    inc    %r8
    jmp    .Lj_loop

.Lnext_i:
    mov    0x10(%rsp), %rax    # restore i
    inc    %rax
    jmp    .Li_loop

.Ldone:
    add    $0x28, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
