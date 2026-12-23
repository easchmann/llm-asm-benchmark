.globl spmv
.type spmv, @function
.text

spmv:
    push   rbp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    push   r10
    push   r11

    mov    r12, [rsp+72]    # y (7th arg on stack)
    mov    r13, rdx         # rowptr
    mov    r14, rcx         # col
    mov    r15, r8          # val
    # r9 = x, rdi = nrows

    test   rdi, rdi
    je     .Ldone

.Lrow_loop:
    mov    rax, [r13]           # start = rowptr[i]
    mov    rcx, [r13+8]         # end   = rowptr[i+1]
    lea    r13, [r13+16]       # advance rowptr by 2 longs

    sub    rcx, rax             # nnz = end - start

    lea    r10, [r14 + rax*8]  # r10 = &col[start]
    lea    r11, [r15 + rax*8]  # r11 = &val[start]

    vpxor  ymm0, ymm0, ymm0    # accumulator = 0

    test   rcx, rcx
    je     .Lreduce

    mov    rsi, rcx
    and    rsi, 3              # rsi = nnz % 4
    mov    rbx, rcx
    shr    rbx, 2              # rbx = nnz / 4 (vector iterations)

    test   rbx, rbx
    jz     .Lremainder

.Lmain_loop:
    vmovdqu    ymm3, [r10]               # load 4 column indices (64-bit)
    vgatherqpd (%r9,%ymm3,8), %ymm1    # gather x[col[0]],x[col[1]],x[col[2]],x[col[3]]
    vmovupd    ymm2, [r11]              # load 4 values
    vmulpd     ymm1, ymm1, ymm2         # val[j] * x[col[j]]
    vaddpd     ymm0, ymm0, ymm1         # accumulate
    add        r10, 32
    add        r11, 32
    dec        rbx
    jnz        .Lmain_loop

.Lremainder:
    test   rsi, rsi
    jz     .Lreduce

.Lrem_loop:
    mov    rax, [r10]              # col index
    movsd  xmm1, [r9 + rax*8]     # x[col]
    movsd  xmm2, [r11]            # val
    mulsd  xmm1, xmm2             # val * x[col]
    addsd  xmm0, xmm1             # accumulate into ymm0[0]
    add    r10, 8
    add    r11, 8
    dec    rsi
    jnz    .Lrem_loop

.Lreduce:
    vextractf128 xmm1, ymm0, 1    # xmm1 = {ymm0[2], ymm0[3]}
    vaddpd     xmm1, xmm1, xmm0   # xmm1 = {s0+s2, s1+s3}
    vhaddpd    xmm1, xmm1, xmm1   # xmm1[0] = s0+s1+s2+s3

    movsd    [r12], xmm1         # y[i] = sum
    add      r12, 8

    dec    rdi
    jnz    .Lrow_loop

.Ldone:
    vzeroupper
    pop    r11
    pop    r10
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret

.size spmv, .-spmv
