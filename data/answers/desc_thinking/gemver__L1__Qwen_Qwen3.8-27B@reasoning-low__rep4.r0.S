.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V ABI:
#   rdi=n, xmm0=alpha, xmm1=beta, rdx=A, rcx=u1, r8=v1, r9=u2
#   [rsp+16]=v2, [rsp+24]=w, [rsp+32]=x, [rsp+40]=y, [rsp+48]=z

gemver:
    push   rbp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    sub    rsp, 48

    # Save alpha/beta on stack
    movsd  [rsp+8], xmm0
    movsd  [rsp+16], xmm1

    # Map all arguments to callee-saved registers
    mov    r12, rdi              # r12 = n
    mov    r13, rdx              # r13 = A
    mov    r14, rcx              # r14 = u1
    mov    r15, r8               # r15 = v1
    mov    rbx,  r9              # rbx  = u2
    mov    rbp,  [rsp+104]      # rbp  = v2
    mov    rsi,  [rsp+112]      # rsi  = w
    mov    rdi,  [rsp+120]      # rdi  = x
    mov    r8,   [rsp+128]      # r8   = y
    mov    r9,   [rsp+136]      # r9   = z
    movsd  xmm6, [rsp+8]        # xmm6 = alpha
    movsd  xmm7, [rsp+16]       # xmm7 = beta

    # ================================================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]  for all i,j
    # ================================================================
    xor    r10, r10               # r10 = i
.p1_outer:
    cmp    r10, r12
    jge    .phase2
    vmovsd xmm0, [r14 + r10*8]   # c1 = u1[i]
    vmovsd xmm1, [rbx + r10*8]   # c2 = u2[i]
    vpbroadcastsd ymm0, xmm0     # ymm0 = [c1]*8
    vpbroadcastsd ymm1, xmm1     # ymm1 = [c2]*8
    mov    rax, r10
    imul   rax, r12
    lea    rcx, [r13 + rax*8]   # rcx = &A[i*n]
    mov    rdx, r15             # rdx = &v1[0]
    mov    r11, rbp             # r11 = &v2[0]
    mov    rax, r12
    shr    rax, 3               # rax = n/8
.p1_vec:
    test   rax, rax
    je     .p1_scalar
    vmovupd ymm2, [rdx]
    vmulpd  ymm0, ymm2
    vmovupd ymm3, [r11]
    vmulpd  ymm1, ymm3
    vaddpd  ymm3, ymm2
    vaddpd  [rcx], ymm2
    vmovupd [rcx], ymm2
    add    rcx, 64
    add    rdx, 64
    add    r11, 64
    dec    rax
    jmp    .p1_vec
.p1_scalar:
    mov    rax, r12
    and    rax, 7
.p1_scalar_loop:
    test   rax, rax
    je     .p1_done
    vmovsd xmm2, [rdx]
    vmulsd xmm0, xmm2
    vmovsd xmm3, [r11]
    vmulsd xmm1, xmm3
    vaddsd xmm3, xmm2
    vaddsd [rcx], xmm2
    vmovsd [rcx], xmm2
    add    rcx, 8
    add    rdx, 8
    add    r11, 8
    dec    rax
    jmp    .p1_scalar_loop
.p1_done:
    inc    r10
    jmp    .p1_outer

    # ================================================================
    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    # ================================================================
.phase2:
    xor    r10, r10               # r10 = column group start
.p2_group:
    cmp    r10, r12
    jge    .phase3
    mov    rax, r12
    sub    rax, r10
    cmp    rax, 8
    jb     .p2_tail
    vpxor  ymm0, ymm0, ymm0     # accumulator = 0
    xor    rax, rax             # j = 0
.p2_inner:
    cmp    rax, r12
    jge    .p2_store
    vmovsd xmm1, [r8 + rax*8]   # y[j]
    vpbroadcastsd ymm1, xmm1
    mov    rcx, rax
    imul   rcx, r12
    lea    rcx, [r13 + rcx*8 + r10*8]  # &A[j*n + r10]
    vmovupd ymm2, [rcx]
    vmulpd  ymm1, ymm2
    vaddpd  ymm2, ymm0
    inc    rax
    jmp    .p2_inner
.p2_store:
    vpbroadcastsd ymm1, xmm7     # ymm1 = [beta]*8
    vmulpd  ymm1, ymm0
    lea    rcx, [rdi + r10*8]
    vaddpd  [rcx], ymm0
    vmovupd [rcx], ymm0
    add    r10, 8
    jmp    .p2_group
.p2_tail:
    mov    rax, r10
.p2_tail_col:
    cmp    rax, r12
    jge    .phase3
    xorpd  xmm0, xmm0           # sum = 0
    xor    rcx, rcx             # j = 0
.p2_tail_inner:
    cmp    rcx, r12
    jge    .p2_tail_store
    mov    rdx, rcx
    imul   rdx, r12
    lea    rdx, [r13 + rdx*8 + rax*8]  # &A[j*n + i]
    vmovsd xmm1, [r8 + rcx*8]
    vmovsd xmm2, [rdx]
    vmulsd xmm1, xmm2
    vaddsd xmm2, xmm0
    inc    rcx
    jmp    .p2_tail_inner
.p2_tail_store:
    vmulsd xmm7, xmm0
    vaddsd [rdi + rax*8], xmm0
    vmovsd [rdi + rax*8], xmm0
    inc    rax
    jmp    .p2_tail_col

    # ================================================================
    # Phase 3: x[i] += z[i]
    # ================================================================
.phase3:
    mov    rax, r12
    shr    rax, 3
    xor    rcx, rcx
.p3_vec:
    test   rax, rax
    je     .p3_scalar
    vmovupd ymm0, [r9 + rcx]
    vaddpd  [rdi + rcx], ymm0
    vmovupd [rdi + rcx], ymm0
    add    rcx, 64
    dec    rax
    jmp    .p3_vec
.p3_scalar:
    mov    rax, r12
    and    rax, 7
    mov    rcx, r12
    shr    rcx, 3
    shl    rcx, 3
.p3_scalar_loop:
    test   rax, rax
    je     .phase4
    vmovsd xmm0, [r9 + rcx*8]
    vaddsd [rdi + rcx*8], xmm0
    vmovsd [rdi + rcx*8], xmm0
    inc    rcx
    dec    rax
    jmp    .p3_scalar_loop

    # ================================================================
    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ================================================================
.phase4:
    xor    r10, r10               # r10 = i (row)
.p4_outer:
    cmp    r10, r12
    jge    .epilogue
    mov    rax, r10
    imul   rax, r12
    lea    rcx, [r13 + rax*8]   # rcx = &A[i*n]
    vpxor  ymm0, ymm0, ymm0
    mov    rax, r12
    shr    rax, 3
    xor    rdx, rdx             # rdx = byte offset
.p4_inner:
    test   rax, rax
    je     .p4_tail
    vmovupd ymm1, [rcx + rdx]
    vmovupd ymm2, [rdi + rdx]
    vmulpd  ymm1, ymm2
    vaddpd  ymm2, ymm0
    add    rdx, 64
    dec    rax
    jmp    .p4_inner
.p4_tail:
    mov    rax, r12
    and    rax, 7
.p4_tail_loop:
    test   rax, rax
    je     .p4_reduce
    vmovsd xmm1, [rcx + rdx]
    vmovsd xmm2, [rdi + rdx]
    vmulsd xmm1, xmm2
    vaddsd xmm2, xmm0
    add    rdx, 8
    dec    rax
    jmp    .p4_tail_loop
.p4_reduce:
    # Reduce 8 doubles in ymm0 to a scalar sum
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm1, xmm0
    vhaddpd xmm0, xmm0, xmm0
    vshufpd xmm1, xmm0, xmm0, 1
    vaddpd  xmm1, xmm0
    vmulsd  xmm6, xmm0
    vaddsd  [rsi + r10*8], xmm0
    vmovsd  [rsi + r10*8], xmm0
    inc    r10
    jmp    .p4_outer

.epilogue:
    vzeroupper
    add    rsp, 48
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret

.size gemver, .-gemver
