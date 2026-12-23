.code64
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
#   [rsp+8]=v2, [rsp+16]=w, [rsp+24]=x, [rsp+32]=y, [rsp+40]=z

gemver:
    push   r15
    push   r14
    push   r13
    push   r12
    push   rbx
    push   rbp
    sub    rsp, 64

    # Stack frame (offsets from rsp):
    # [rsp+0]  .. [rsp+15]   = alpha, beta (saved)
    # [rsp+16] .. [rsp+31]   = broadcast scratch (two doubles)
    # [rsp+32] .. [rsp+63]   = free
    # [rsp+64] = saved rbp
    # [rsp+72] = saved rbx
    # [rsp+80] = saved r12
    # [rsp+88] = saved r13
    # [rsp+96] = saved r14
    # [rsp+104]= saved r15
    # [rsp+112]= return address
    # [rsp+120]= v2 (original [rsp+8])
    # [rsp+128]= w  (original [rsp+16])
    # [rsp+136]= x  (original [rsp+24])
    # [rsp+144]= y  (original [rsp+32])
    # [rsp+152]= z  (original [rsp+40])

    # Save alpha and beta
    movsd  0(%rsp), xmm0
    movsd  8(%rsp), xmm1

    # Map arguments to callee-saved registers
    mov    r12, rdi              # r12 = n
    mov    r13, rdx              # r13 = A
    mov    r14, rcx              # r14 = u1
    mov    r15, r8               # r15 = v1
    mov    rbx,  r9              # rbx  = u2
    mov    rbp,  120(%rsp)      # rbp  = v2
    mov    r11,  128(%rsp)      # r11  = w
    mov    rdi,  136(%rsp)      # rdi  = x
    mov    r8,   144(%rsp)      # r8   = y
    mov    r9,   152(%rsp)      # r9   = z

    # Keep alpha in xmm6, beta in xmm7
    movsd  0(%rsp), xmm6
    movsd  8(%rsp), xmm7

    # ================================================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ================================================================
    xor    r10, r10
.p1_outer:
    cmp    r10, r12
    jge    .phase2

    vmovsd  xmm0, [r14 + r10*8]   # xmm0 = u1[i]
    vmovsd  xmm1, [rbx + r10*8]   # xmm1 = u2[i]
    movsd   16(%rsp), xmm0        # store for broadcast
    movsd   24(%rsp), xmm1
    vpbroadcastsd ymm0, 16(%rsp)  # ymm0 = [u1[i]]*8
    vpbroadcastsd ymm1, 24(%rsp)  # ymm1 = [u2[i]]*8

    mov     rax, r10
    imul    rax, r12
    lea     rcx, [r13 + rax*8]   # rcx = &A[i*n]
    mov     rdx, r15             # rdx = v1
    mov     rsi, rbp             # rsi = v2
    mov     rax, r12
    shr     rax, 3

.p1_vec:
    test    rax, rax
    je      .p1_scalar
    vmovupd ymm2, [rdx]
    vmulpd  ymm2, ymm0
    vmovupd ymm3, [rsi]
    vmulpd  ymm3, ymm1
    vaddpd  ymm2, ymm3
    vaddpd  ymm2, [rcx]
    vmovupd [rcx], ymm2
    add     rcx, 64
    add     rdx, 64
    add     rsi, 64
    dec     rax
    jmp     .p1_vec

.p1_scalar:
    mov     rax, r12
    and     rax, 7
.p1_scalar_loop:
    test    rax, rax
    je      .p1_done
    vmovsd  xmm2, [rdx]
    vmulsd  xmm2, xmm0
    vmovsd  xmm3, [rsi]
    vmulsd  xmm3, xmm1
    vaddsd  xmm2, xmm3
    vaddsd  xmm2, [rcx]
    vmovsd  [rcx], xmm2
    add     rcx, 8
    add     rdx, 8
    add     rsi, 8
    dec     rax
    jmp     .p1_scalar_loop

.p1_done:
    inc     r10
    jmp     .p1_outer

    # ================================================================
    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    # ================================================================
.phase2:
    xor    r10, r10
.p2_group:
    cmp    r10, r12
    jge    .phase3
    mov    rax, r12
    sub    rax, r10
    cmp    rax, 8
    jb     .p2_tail

    vpxor  ymm0, ymm0, ymm0     # accumulator = 0
    xor    rax, rax             # rax = j (row index)
.p2_inner:
    cmp    rax, r12
    jge    .p2_store
    vmovsd  xmm1, [r8 + rax*8]   # y[j]
    movsd   16(%rsp), xmm1
    vpbroadcastsd ymm1, 16(%rsp)
    mov     rcx, rax
    imul    rcx, r12
    lea     rcx, [rcx*8 + r13 + r10*8]
    vmovupd ymm2, [rcx]
    vmulpd  ymm1, ymm2
    vaddpd  ymm0, ymm1
    inc     rax
    jmp     .p2_inner

.p2_store:
    movsd   16(%rsp), xmm7       # store beta
    vpbroadcastsd ymm1, 16(%rsp)
    vmulpd  ymm1, ymm0
    lea     rcx, [rdi + r10*8]
    vaddpd  ymm1, [rcx]
    vmovupd [rcx], ymm1
    add     r10, 8
    jmp     .p2_group

.p2_tail:
    mov    rax, r10
.p2_tail_col:
    cmp    rax, r12
    jge    .phase3
    xorpd  xmm0, xmm0
    xor    rcx, rcx
.p2_tail_inner:
    cmp    rcx, r12
    jge    .p2_tail_store
    mov    rdx, rcx
    imul   rdx, r12
    lea    rdx, [rdx*8 + r13 + rax*8]
    vmovsd xmm1, [r8 + rcx*8]
    vmovsd xmm2, [rdx]
    vmulsd xmm1, xmm2
    vaddsd xmm0, xmm1
    inc    rcx
    jmp    .p2_tail_inner

.p2_tail_store:
    vmulsd xmm0, xmm7
    vaddsd xmm0, [rdi + rax*8]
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
    vaddpd  ymm0, [rdi + rcx]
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
    vaddsd xmm0, [rdi + rcx*8]
    vmovsd [rdi + rcx*8], xmm0
    inc    rcx
    dec    rax
    jmp    .p3_scalar_loop

    # ================================================================
    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ================================================================
.phase4:
    xor    r10, r10
.p4_outer:
    cmp    r10, r12
    jge    .epilogue
    mov    rax, r10
    imul   rax, r12
    lea    rcx, [r13 + rax*8]
    vpxor  ymm0, ymm0, ymm0
    xorpd  xmm1, xmm1
    mov    rax, r12
    shr    rax, 3
    xor    rdx, rdx
.p4_inner:
    test   rax, rax
    je     .p4_tail
    vmovupd ymm2, [rcx + rdx]
    vmovupd ymm3, [rdi + rdx]
    vmulpd  ymm2, ymm3
    vaddpd  ymm0, ymm2
    add     rdx, 64
    dec     rax
    jmp     .p4_inner

.p4_tail:
    mov    rax, r12
    and    rax, 7
.p4_tail_loop:
    test   rax, rax
    je     .p4_reduce
    vmovsd xmm2, [rcx + rdx]
    vmovsd xmm3, [rdi + rdx]
    vmulsd xmm2, xmm3
    vaddsd xmm1, xmm2
    add    rdx, 8
    dec    rax
    jmp    .p4_tail_loop

.p4_reduce:
    vextractf128 xmm2, ymm0, 1
    vaddpd  xmm2, xmm0
    vshufpd xmm3, xmm2, xmm2, 1
    vaddpd  xmm2, xmm3
    vshufpd xmm3, xmm2, xmm2, 1
    vaddpd  xmm2, xmm3
    vaddsd  xmm2, xmm1
    vmulsd  xmm2, xmm6
    vaddsd  xmm2, [r11 + r10*8]
    vmovsd  [r11 + r10*8], xmm2
    inc    r10
    jmp    .p4_outer

.epilogue:
    vzeroupper
    add    rsp, 64
    pop    rbp
    pop    rbx
    pop    r12
    pop    r13
    pop    r14
    pop    r15
    ret

.size gemver, .-gemver
