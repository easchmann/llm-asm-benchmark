    .section .text
    .p2align 5
    .globl spmv
    .type spmv, @function

spmv:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Save arguments into callee-saved registers
    # System V: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, [rsp+8]=y
    mov    %rdi, %r12            # r12 = nrows
    mov    %rdx, %r14            # r14 = rowptr
    mov    %rcx, %r15            # r15 = col
    mov    %r8,  %rbx            # rbx = val
    mov    %r9,  %r13            # r13 = x
    mov    48(%rsp), %r11       # r11 = y (7th arg, offset by 5 pushes)

    xor    %ecx, %ecx            # i = 0 (row index)

.row_loop:
    cmp    %r12, %rcx
    jae    .done

    # Load CSR row boundaries
    mov    (%r14,%rcx,8), %rax   # rax = rowptr[i]   (start index)
    mov    8(%r14,%rcx,8), %r10  # r10 = rowptr[i+1] (end index)

    # Initialize accumulators
    vpxor  %ymm0, %ymm0, %ymm0   # ymm0 = 0 (vector accumulator)
    xorpd  %xmm1, %xmm1          # xmm1 = 0 (scalar tail accumulator)

    # --- 4-wide AVX loop ---
.vec_loop:
    lea    4(%rax), %rdi
    cmp    %rdi, %r10            # if fewer than 4 remain, go to scalar tail
    jb     .scalar_tail

    # Load 4 column indices and compute byte offsets into x
    vmovdqu (%r15,%rax,8), %ymm1   # ymm1 = [col[k] .. col[k+3]]
    vpsllq $3, %ymm1, %ymm1        # ymm1 = byte offsets

    # Gather x values using 128-bit gathers (2 doubles each)
    vextractf128 $0, %ymm1, %xmm2  # xmm2 = low two byte offsets
    vextractf128 $1, %ymm1, %xmm3  # xmm3 = high two byte offsets
    vgatherqpd (%r13,%xmm2), %xmm4 # xmm4 = [x[col[k]], x[col[k+1]]]
    vgatherqpd (%r13,%xmm3), %xmm5 # xmm5 = [x[col[k+2]], x[col[k+3]]]

    # Combine into YMM: ymm4 = [x[c0], x[c1], x[c2], x[c3]]
    vmovlhps %xmm4, %ymm4           # ymm4 = [x[c0], x[c1], x[c0], x[c1]]
    vinsertf128 $1, %xmm5, %ymm4, %ymm4  # ymm4 = [x[c0], x[c1], x[c2], x[c3]]

    # Load 4 values and multiply-accumulate
    vmovdqu (%rbx,%rax,8), %ymm6   # ymm6 = [val[k] .. val[k+3]]
    vmulpd %ymm6, %ymm4, %ymm4     # ymm4 = val * x[col]
    vaddpd %ymm4, %ymm0, %ymm0     # accumulate

    add    $4, %rax
    jmp    .vec_loop

    # --- Scalar tail (0..3 remaining elements) ---
.scalar_tail:
    cmp    %r10, %rax
    jae    .row_done
    mov    (%r15,%rax,8), %rdi    # rdi = col[k]
    movsd  (%r13,%rdi,8), %xmm2  # xmm2 = x[col[k]]
    mulsd  (%rbx,%rax,8), %xmm2  # xmm2 = val[k] * x[col[k]]
    addsd  %xmm2, %xmm1          # tail_sum += product
    inc    %rax
    jmp    .scalar_tail

    # --- Horizontal sum and store ---
.row_done:
    vextractf128 $0, %ymm0, %xmm2   # xmm2 = [a, b]
    vextractf128 $1, %ymm0, %xmm3   # xmm3 = [c, d]
    addpd    %xmm2, %xmm3           # xmm3 = [a+c, b+d]
    movhlps  %xmm3, %xmm2           # xmm2 low = b+d
    addsd    %xmm2, %xmm3           # xmm3 low = a+b+c+d
    addsd    %xmm1, %xmm3           # add scalar tail
    movsd    %xmm3, (%r11,%rcx,8)  # y[i] = sum

    inc    %rcx
    jmp    .row_loop

.done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size spmv, .-spmv
