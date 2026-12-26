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
    # After pushing 6 registers, the stack layout is:
    # rsp+0:  rbp
    # rsp+8:  r15
    # rsp+16: r14
    # rsp+24: r13
    # rsp+32: r12
    # rsp+40: rbx
    # rsp+48: A (8th arg)
    # rsp+56: B (9th arg)
    movq  48(%rsp), %rbx       # rbx = A
    movq  56(%rsp), %r12       # r12 = B
    movq  %rdi,     %r13       # r13 = ni
    movq  %rsi,     %r14       # r14 = nj
    movq  %rdx,     %r15       # r15 = nk

    # alpha is in rcx (double), beta is in r8 (double)
    # Store them on the stack for broadcast loads
    # We will use rsp+72 and rsp+80 to be safe from any other usage
    movq  %rcx, 72(%rsp)
    movq  %r8,  80(%rsp)

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd 72(%rsp), %ymm0   # ymm0 = alpha
    vbroadcastsd 80(%rsp), %ymm1   # ymm1 = beta

    xorq  %r10, %r10               # i = 0

.Li_loop:
    cmpq  %r13, %r10
    jge   .Ldone

    # Compute ptrA = A + i * nk * 8
    movq  %r10, %rcx
    imulq %r15, %rcx
    leaq  (%rbx, %rcx, 8), %r11    # r11 = ptrA (A + i * nk * 8)

    # Compute ptrC = C + i * nj * 8
    movq  %r10, %rcx
    imulq %r14, %rcx
    leaq  (%r9, %rcx, 8), %r8      # r8 = ptrC (C + i * nj * 8)

    xorq  %rcx, %rcx               # j = 0

.Lj_loop:
    cmpq  %r14, %rcx
    jge   .Lnext_i

    # Check if we can process a full block of 4
    leaq  $4(%rcx), %rdx
    cmpq  %r14, %rdx
    jg    .Lj_tail

    # Save current j value in a register that is not used for other purposes
    # We can use rax to store j for the current block, but rax is used in k-loop.
    # Let's store j in r10? No, r10 is i. 
    # We can use r11? No, r11 is ptrA.
    # We can use r12? No, r12 is baseB.
    # We can use r13? No, r13 is ni.
    # We can use r14? No, r14 is nj.
    # We can use r15? No, r15 is nk.
    # We can use rbp? It's saved, so we can use it.
    movq  %rcx, %rbp               # rbp = j

    # Compute address for C[i, j:j+3]
    leaq  (%r8, %rbp, 8), %rdx     # rdx = &C[i, j]

    # ymm2 = beta * C[i, j:j+3]
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2

    xorq  %rax, %rax               # k = 0
    movq  %r15, %rdx               # rdx = nk (for loop)

.Lk_loop:
    # Load A[i, k] and multiply by alpha
    # A[i, k] is at r11 + k * 8
    leaq  (%r11, %rax, 8), %rcx    # rcx = &A[i, k]
    vbroadcastsd (%rcx), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3

    # Load B[k, j:j+3]
    # B is nk x nj, row k has nj elements
    # B[k, j] is at r12 + k * nj * 8 + j * 8
    leaq  (%r12, %rax, %r14), %rdx # rdx = &B[k, 0] (k * nj)
    leaq  (%rdx, %rbp, 8), %rdx    # rdx = &B[k, j]
    vmovupd (%rdx), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    incq  %rax
    cmpq  %r15, %rax
    jl    .Lk_loop

    # Store result back to C[i, j:j+3]
    leaq  (%r8, %rbp, 8), %rcx     # rcx = &C[i, j]
    vmovupd %ymm2, (%rcx)

    addq  $4, %rbp
    jmp   .Lj_loop

.Lj_tail:
.Ltail_elem:
    cmpq  %r14, %rcx
    jge   .Lnext_i

    # Compute address for C[i, j]
    leaq  (%r8, %rcx, 8), %r9      # r9 = &C[i, j]

    # xmm2 = beta * C[i, j]
    movsd (%r9), %xmm2
    vmulsd 80(%rsp), %xmm2, %xmm2

    # Save j * 8 for B indexing
    leaq  (%rcx, %rcx, 7), %r10    # r10 = j * 8

    xorq  %rax, %rax               # k = 0
    movq  %r15, %rdx               # rdx = nk

.Lk_tail:
    # Load A[i, k] * alpha
    # A[i, k] is at r11 + k * 8
    leaq  (%r11, %rax, 8), %rcx    # rcx = &A[i, k]
    movsd (%rcx), %xmm3
    vmulsd 72(%rsp), %xmm3, %xmm3

    # Load B[k, j]
    # B[k, j] is at r12 + k * nj * 8 + j * 8
    leaq  (%r12, %rax, %r14), %rdx # rdx = &B[k, 0]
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
