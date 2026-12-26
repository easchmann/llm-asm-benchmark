    .text
    .globl spmv
    .type spmv, @function
    .size spmv, .-spmv

spmv:
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15

    mov    r12, [rsp+48]       # y (7th arg on stack)
    mov    r13, rdx            # rowptr
    mov    r14, rcx            # col
    mov    r15, r8             # val
    # rdi = nrows, r9 = x

    xor    eax, eax            # i = 0

.row_loop:
    mov    rbx, [r13+rax*8]    # start = rowptr[i]
    mov    rcx, [r13+rax*8+8]  # end   = rowptr[i+1]

    vpxor  ymm0, ymm0, ymm0    # accumulator = 0

    mov    r11, rcx
    sub    r11, rbx            # count = end - start
    mov    r10, rbx            # r10 = current nnz index

    # --- vector inner loop (4 nnz at a time) ---
.vec_loop:
    cmp    r11, $4
    jl     .scalar_tail

    vmovdqu ymm1, [r14+r10*8]  # load 4 int64 column indices
    vpsllq  $3, ymm1           # byte offset = col * 8
    vgatherdpd ymm1(r9), ymm2  # ymm2 = x[col[i..i+3]]
    vmulpd  [r15+r10*8], ymm2  # ymm2 *= val[i..i+3]
    vaddpd  ymm2, ymm0         # ymm0 += ymm2

    add    r10, $4
    sub    r11, $4
    jmp    .vec_loop

    # --- scalar tail (0..3 remaining nnz) ---
.scalar_tail:
    test   r11, r11
    je     .done_row

    mov    rbx, [r14+r10*8]     # col index
    movsd  xmm1, [r9+rbx*8]     # xmm1 = x[col]
    mulsd  xmm1, [r15+r10*8]    # xmm1 = val * x[col]
    vmovsd ymm2, xmm1           # zero-extend to ymm2
    vaddpd ymm0, ymm2           # ymm0 += ymm2
    add    r10, $1
    dec    r11
    jmp    .scalar_tail

    # --- horizontal reduction and store ---
.done_row:
    vmovlpd xmm1, ymm0          # xmm1 = {a, b}
    vmovhpd xmm0, ymm0          # xmm0 = {c, d}
    vaddpd  xmm0, xmm1          # xmm0 = {a+c, b+d}
    vshufpd $0x01, xmm0, xmm1  # xmm1 = {b+d, a+c}
    vaddpd  xmm0, xmm1          # xmm0 = {sum, sum}
    movsd   [r12+rax*8], xmm0  # y[i] = sum

    inc    rax
    cmp    rax, rdi
    jl     .row_loop

    vzeroupper
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    ret
