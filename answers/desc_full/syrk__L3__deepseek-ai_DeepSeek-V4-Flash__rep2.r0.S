.text
.globl syrk
.type syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
# rdx = C, rcx = A

syrk:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx

    # Save parameters
    movq  %rdi, %r8          # n
    movq  %rsi, %r9          # m
    movq  %rdx, %r10         # C
    movq  %rcx, %r11         # A

    # Offsets: row length for C = n, for A = m
    # We'll use r12 = m (contant), r13 = n for loops
    movq  %r9, %r12          # m
    movq  %r8, %r13          # n

    # If alpha==0, only handle beta*C part.
    # We'll still do general code; small optimization could be added.

    # Loop over i = 0 .. n-1
    xorq  %r14, %r14         # i = 0
.Li_loop:
    cmpq  %r13, %r14
    jge   .Ldone

    # Loop over j = 0 .. i   (lower triangle)
    xorq  %r15, %r15         # j = 0
.Lj_loop:
    cmpq  %r14, %r15
    jg    .Lnext_i

    # Compute C[i*n + j] = beta*C[i*n+j] + alpha * sum_{k=0}^{m-1} A[i*m+k]*A[j*m+k]
    # We'll accumulate in xmm3 (double)
    vxorpd %xmm3, %xmm3, %xmm3    # sum = 0.0

    xorq  %rbx, %rbx         # k = 0
.Lk_loop:
    cmpq  %r12, %rbx
    jge   .Lend_k

    # A[i*m + k]
    movq  %r14, %rax
    imulq %r12, %rax
    addq  %rbx, %rax
    movsd (%r11,%rax,8), %xmm4

    # A[j*m + k]
    movq  %r15, %rcx
    imulq %r12, %rcx
    addq  %rbx, %rcx
    movsd (%r11,%rcx,8), %xmm5

    # sum += A[i*m+k] * A[j*m+k]
    vmulsd %xmm5, %xmm4, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3

    incq  %rbx
    jmp   .Lk_loop
.Lend_k:

    # C element index = i*n + j
    movq  %r14, %rax
    imulq %r13, %rax
    addq  %r15, %rax
    movsd (%r10,%rax,8), %xmm7     # C_ij

    # beta*C_ij
    vmulsd %xmm1, %xmm7, %xmm7

    # alpha * sum
    vmulsd %xmm0, %xmm3, %xmm8

    # C_ij = alpha*sum + beta*C_ij
    vaddsd %xmm7, %xmm8, %xmm9
    movsd  %xmm9, (%r10,%rax,8)

    incq  %r15
    jmp   .Lj_loop

.Lnext_i:
    incq  %r14
    jmp   .Li_loop

.Ldone:
    popq  %rbx
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    ret
.size syrk, .-syrk
