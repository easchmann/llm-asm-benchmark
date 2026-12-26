    .globl gemm
    .text
    .type gemm, @function

gemm:
    push   rbp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    push   r10
    sub    rsp, 16

    # Save arguments to callee-saved registers
    mov    r14, rdi          # r14 = ni
    mov    r15, rsi          # r15 = nj
    mov    rbx, rdx          # rbx = nk
    mov    r12, r8           # r12 = C base
    mov    r13, r9           # r13 = A base
    mov    rbp, [rsp+80]    # rbp = B base (8th arg on stack)

    # Precompute B row stride in bytes
    mov    r10, rsi
    shl    r10, 3            # r10 = nj * 8

    # Store alpha and beta locally
    movsd  [rsp], xmm0       # alpha
    movsd  [rsp+8], xmm1     # beta

    # Outer loop: for i = 0 .. ni-1
    xor    eax, eax
.Li_loop:
    # Compute row pointers: &C[i][0] and &A[i][0]
    mov    rcx, rax
    imul   rcx, r15          # rcx = i * nj
    lea    r8, [r12 + rcx*8] # r8 = &C[i][0]

    mov    rcx, rax
    imul   rcx, rbx          # rcx = i * nk
    lea    r9, [r13 + rcx*8] # r9 = &A[i][0]

    # Set up j-loop counters
    mov    ecx, r15
    shr    ecx, 2            # vector iterations = nj / 4
    mov    edi, r15
    and    edi, 3            # scalar remainder = nj % 4

    xor    edx, edx          # column byte offset = 0

    # Vector j-loop: process 4 columns at a time
.Lj_vec:
    # Accumulate dot product over k
    vxorpd ymm0, ymm0, ymm0
    mov    rax, r9           # rax = A pointer (starts at &A[i][0])
    lea    r11, [rbp + rdx]  # r11 = B pointer (starts at &B[0][col])
    mov    esi, 0            # k = 0

.Lk_vec:
    vbroadcastsd ymm1, [rax] # ymm1 = A[i][k] broadcast to 4 lanes
    vmovupd  ymm2, [r11]     # ymm2 = B[k][col..col+3]
    vmulpd   ymm2, ymm1, ymm2
    vaddpd   ymm0, ymm0, ymm2
    add      rax, 8
    add      r11, r10
    inc      esi
    cmp      esi, rbx
    jl       .Lk_vec

    # C[i][col..col+3] = alpha * sum + beta * C[i][col..col+3]
    vmovupd  ymm2, [r8 + rdx]

    vmulsd   xmm1, [rsp]
    vbroadcastsd ymm1, xmm1
    vmulpd   ymm1, ymm0, ymm1   # ymm1 = alpha * sum

    vmulsd   xmm1, [rsp+8]
    vbroadcastsd ymm1, xmm1
    vmulpd   ymm1, ymm2, ymm1   # ymm1 = beta * C

    vaddpd   ymm0, ymm0, ymm1   # ymm0 = alpha*sum + beta*C
    vmovupd  [r8 + rdx], ymm0

    add      rdx, 32
    dec      ecx
    jg       .Lj_vec

    # Scalar j-loop: handle remaining nj%4 columns
.Lj_scalar:
    vxorpd   xmm0, xmm0
    mov      rax, r9
    lea      r11, [rbp + rdx]
    mov      esi, 0

.Lk_scalar:
    movsd    xmm1, [rax]
    movsd    xmm2, [r11]
    mulsd    xmm1, xmm2
    addsd    xmm0, xmm1
    add      rax, 8
    add      r11, r10
    inc      esi
    cmp      esi, rbx
    jl       .Lk_scalar

    # C[i][col] = alpha * sum + beta * C[i][col]
    mulsd    xmm0, [rsp]
    movsd    xmm2, [r8 + rdx]
    mulsd    xmm2, [rsp+8]
    addsd    xmm0, xmm2
    movsd    [r8 + rdx], xmm0

    add      rdx, 8
    dec      edi
    jg       .Lj_scalar

    # Next row
    inc      rax
    cmp      rax, r14
    jl       .Li_loop

    vzeroupper
    add    rsp, 16
    pop    r10
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret

    .size gemm, .-gemm
