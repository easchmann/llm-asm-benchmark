.text
.globl syrk
.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments
    mov %rdi, %r8      # n
    mov %rsi, %r9      # m
    mov %rdx, %r10     # C
    mov %rcx, %r11     # A

    # scalar constants
    vbroadcastsd %xmm0, %ymm2   # ymm2 = alpha broadcast
    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta broadcast

    # Loop over i rows of C
    xor %r12, %r12              # i = 0
.Lloop_i:
    # Compute row pointer for A: A + i*m
    mov %r9, %rax
    imul %r12, %rax
    lea (%r11,%rax,8), %r13     # r13 = A + i*m*8

    # C row pointer: C + i*n
    mov %r8, %rax
    imul %r12, %rax
    lea (%r10,%rax,8), %r14     # r14 = C + i*n*8

    # Loop over columns j = 0 .. i
    xor %r15, %r15              # j = 0
.Lloop_j:
    # sum = 0
    vxorpd %xmm4, %xmm4, %xmm4  # scalar accumulator

    xor %rbx, %rbx              # k = 0

    # k loop
.Lloop_k:
    # load A[i*m + k]
    mov %rbx, %rax
    vmovsd (%r13,%rax,8), %xmm5

    # load A[j*m + k]
    mov %r9, %rax
    imul %r15, %rax
    add %rbx, %rax
    vmovsd (%r11,%rax,8), %xmm6

    vfmadd231sd %xmm5, %xmm6, %xmm4   # sum += A[i,k] * A[j,k]

    inc %rbx
    cmp %r9, %rbx
    jl .Lloop_k

    # now compute C[i*n + j] = alpha*sum + beta*C[i*n + j]
    mov %r8, %rax
    imul %r12, %rax
    add %r15, %rax
    lea (%r10,%rax,8), %rax
    vmovsd (%rax), %xmm7      # old C value

    vmulsd %xmm2, %xmm4, %xmm8   # alpha * sum
    vmulsd %xmm3, %xmm7, %xmm9   # beta * old C
    vaddsd %xmm8, %xmm9, %xmm10
    vmovsd %xmm10, (%rax)

    inc %r15
    cmp %r12, %r15
    jle .Lloop_j

    inc %r12
    cmp %r8, %r12
    jl .Lloop_i

.done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size syrk, .-syrk
