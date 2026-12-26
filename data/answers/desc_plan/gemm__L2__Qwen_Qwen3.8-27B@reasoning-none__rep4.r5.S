.text
.globl gemm
.type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
#
# System V x86-64 calling convention:
# rdi: ni
# rsi: nj
# rdx: nk
# xmm0: alpha
# xmm1: beta
# rcx: C
# r8:  A
# r9:  B

gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    movq %rdi, %r12       # ni
    movq %rsi, %r13       # nj
    movq %rdx, %r14       # nk
    movapd %xmm0, %xmm15  # alpha
    movapd %xmm1, %xmm14  # beta
    movq %rcx, %r15       # C
    movq %r8, %r10        # A
    movq %r9, %r11        # B

    xorl %ebx, %ebx       # i = 0

.Lloop_i:
    cmpq %r12, %rbx
    jge .Lend_i

    # A row ptr: A + i * nk * 8
    movq %r14, %rcx
    imulq %rbx, %rcx
    leaq (%r10,%rcx,8), %r9   # r9 = A[i]

    # C row ptr: C + i * nj * 8
    movq %r13, %rcx
    imulq %rbx, %rcx
    leaq (%r15,%rcx,8), %rax  # rax = C[i]

    xorl %e8, %e8             # j = 0 (in r8)

.Lloop_j:
    cmpq %r13, %r8
    jge .Lend_j

    # Check if 4 columns available
    movq %r13, %rcx
    subq %r8, %rcx
    cmpq $4, %rcx
    jl .Ltail_j

    # --- Vector Block (4 columns) ---
    vxorpd %ymm0, %ymm0, %ymm0  # acc = 0

    xorl %edi, %edi        # k = 0

.Lloop_k_vec:
    cmpq %r14, %rdi
    jge .Lend_k_vec

    # Load a = A[i][k]
    # r9 is A[i], k is rdi
    vbroadcastsd (%r9,%rdi,8), %ymm2

    # Load b_vec = B[k][j:j+4]
    # B ptr = B + (k * nj + j) * 8
    movq %r13, %rcx
    imulq %rdi, %rcx       # k * nj
    addq %r8, %rcx          # k * nj + j
    leaq (%r11,%rcx,8), %rdx # rdx = B[k][j]

    vmovupd (%rdx), %ymm1   # Load 4 doubles

    vmulpd %ymm1, %ymm2, %ymm1  # ymm1 = a * b_vec
    vaddpd %ymm1, %ymm0, %ymm0  # acc += ymm1

    incq %rdi
    jmp .Lloop_k_vec

.Lend_k_vec:
    # Finalize
    # C ptr = C[i][j] = rax + j*8
    # rax holds C[i] base
    leaq (%rax,%r8,8), %rdx

    vmovupd (%rdx), %ymm1    # Load C
    vmulpd %xmm14, %ymm1, %ymm1  # beta * C (broadcast beta from xmm14)
    vmulpd %xmm15, %ymm0, %ymm0  # alpha * acc (broadcast alpha from xmm15)
    vaddpd %ymm1, %ymm0, %ymm0   # alpha*acc + beta*C
    vmovupd %ymm0, (%rdx)      # Store C

    addq $4, %r8
    jmp .Lloop_j

.Ltail_j:
    # Handle remaining 1-3 columns
    # Process scalar columns one by one
    # j is in r8
    cmpq %r13, %r8
    jge .Lend_j

    vxorpd %xmm0, %xmm0, %xmm0  # acc = 0

    xorl %edi, %edi
.Lloop_k_scalar:
    cmpq %r14, %rdi
    jge .Lend_k_scalar

    # a = A[i][k]
    vmovsd (%r9,%rdi,8), %xmm2

    # b = B[k][j]
    movq %r13, %rcx
    imulq %rdi, %rcx
    addq %r8, %rcx
    leaq (%r11,%rcx,8), %rdx

    vmovsd (%rdx), %xmm1
    vmulsd %xmm1, %xmm2, %xmm1  # a * b
    vaddsd %xmm1, %xmm0, %xmm0  # acc += a*b

    incq %rdi
    jmp .Lloop_k_scalar

.Lend_k_scalar:
    # Finalize
    leaq (%rax,%r8,8), %rdx
    vmovsd (%rdx), %xmm1
    vmulsd %xmm14, %xmm1, %xmm1
    vmulsd %xmm15, %xmm0, %xmm0
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)

    addq $1, %r8
    jmp .Ltail_j

.Lend_j:
    incq %rbx
    jmp .Lloop_i

.Lend_i:
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size gemm, .-gemm
