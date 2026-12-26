    .text
    .globl gemm
    .type gemm, @function

# Function signature (System V AMD64 ABI):
# RDI: ni, RSI: nj, RDX: nk, RCX: alpha, R8: beta, R9: C, [RSP+8]: A, [RSP+16]: B

gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Load A and B from stack
    movq  8(%rsp),  %rbx       # rbx = A
    movq  16(%rsp), %r12       # r12 = B
    movq  %rdi,     %r13       # r13 = ni
    movq  %rsi,     %r14       # r14 = nj
    movq  %rdx,     %r15       # r15 = nk

    # alpha is in rcx (double), beta is in r8 (double)
    # Store them on the stack for broadcast loads
    movq  %rcx, 48(%rsp)
    movq  %r8,  56(%rsp)

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd 48(%rsp), %ymm0   # ymm0 = alpha
    vbroadcastsd 56(%rsp), %ymm1   # ymm1 = beta

    xorq  %r10, %r10               # i = 0

.Li_loop:
    cmpq  %r13, %r10
    jge   .Ldone

    # Compute ptrA = A + i * nk * 8
    movq  %r10, %rcx
    imulq %r15, %rcx
    shlq  $3, %rcx
    leaq  (%rbx, %rcx), %r11       # r11 = ptrA

    # Compute ptrC = C + i * nj * 8
    movq  %r10, %rcx
    imulq %r14, %rcx
    shlq  $3, %rcx
    leaq  (%r9, %rcx), %r8         # r8 = ptrC

    xorq  %rcx, %rcx               # j = 0

.Lj_loop:
    cmpq  %r14, %rcx
    jge   .Lnext_i

    # Check if we can process a full block of 4
    leaq  $4(%rcx), %rdx
    cmpq  %r14, %rdx
    jg    .Lj_tail

    # Save current j value
    movq  %rcx, 64(%rsp)

    # Compute address for C[i, j:j+3]
    movq  %rcx, %rdx
    shlq  $3, %rdx
    leaq  (%r8, %rdx), %rdx        # rdx = &C[i, j]

    # ymm2 = beta * C[i, j:j+3]
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2

    xorq  %rax, %rax               # k = 0
    movq  %r15, %rdx               # rdx = nk (for loop)

.Lk_loop:
    # Load A[i, k] and multiply by alpha
    movq  %rax, %rcx
    shlq  $3, %rcx
    leaq  (%r11, %rcx), %rcx       # rcx = &A[i, k]
    vbroadcastsd (%rcx), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3

    # Load B[k, j:j+3]
    # B is nk x nj, row k has nj elements
    movq  %rax, %rdx
    imulq %r14, %rdx
    shlq  $3, %rdx
    leaq  (%r12, %rdx), %rdx       # rdx = &B[k, 0]
    movq  64(%rsp), %rcx           # rcx = j
    shlq  $3, %rcx
    addq  %rcx, %rdx               # rdx = &B[k, j]
    vmovupd (%rdx), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    incq  %rax
    cmpq  %r15, %rax
    jl    .Lk_loop

    # Store result back to C[i, j:j+3]
    movq  64(%rsp), %rcx
    shlq  $3, %rcx
    leaq  (%r8, %rcx), %rcx
    vmovupd %ymm2, (%rcx)

    addq  $4, %rcx
    jmp   .Lj_loop

.Lj_tail:
.Ltail_elem:
    cmpq  %r14, %rcx
    jge   .Lnext_i

    # Compute address for C[i, j]
    movq  %rcx, %rdx
    shlq  $3, %rdx
    leaq  (%r8, %rdx), %r9         # r9 = &C[i, j]

    # xmm2 = beta * C[i, j]
    movsd (%r9), %xmm2
    vmulsd 56(%rsp), %xmm2, %xmm2

    # Save j * 8 for B indexing
    movq  %rcx, %r10
    shlq  $3, %r10

    xorq  %rax, %rax               # k = 0
    movq  %r15, %rdx               # rdx = nk

.Lk_tail:
    # Load A[i, k] * alpha
    movq  %rax, %rcx
    shlq  $3, %rcx
    leaq  (%r11, %rcx), %rcx       # rcx = &A[i, k]
    movsd (%rcx), %xmm3
    vmulsd 48(%rsp), %xmm3, %xmm3

    # Load B[k, j]
    movq  %rax, %rdx
    imulq %r14, %rdx
    shlq  $3, %rdx
    leaq  (%r12, %rdx), %rdx       # rdx = &B[k, 0]
    addq  %r10, %rdx               # rdx = &B[k, j]
    movsd (%rdx), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2

    incq  %rax
    cmpq  %r15, %rax
    jl    .Lk_tail

    movsd %xmm2, (%r9)

    incq  %rcx
    jmp   .Ltail_elem

.Lnext_i:
    incq  %r10
    jmp   .Li_loop

.Ldone:
    popq  %rbp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
