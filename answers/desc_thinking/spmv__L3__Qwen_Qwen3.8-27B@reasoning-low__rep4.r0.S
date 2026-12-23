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
    xorpd  %xmm1, %xmm1         # xmm1 = 0 (scalar tail accumulator)

    # --- 4-wide AVX loop ---
.vec_loop:
    lea    4(%rax), %rdi
    cmp    %rdi, %r10            # r10 - (rax+4); CF=1 if fewer than 4 remain
    jb     .scalar_tail

    vmovdqu (%r15,%rax,8), %ymm1   # ymm1 = [col[k] .. col[k+3]]
    vpsllq $3, %ymm1, %ymm1        # ymm1 *= 8 (byte offsets into x)
    vgatherqpd (%r13,%ymm1), %ymm2 # ymm2 = [x[col[k]] .. x[col[k+3]]]
    vmovupd (%rbx,%rax,8), %ymm3   # ymm3 = [val[k] .. val[k+3]]
    vmulpd %ymm3, %ymm2, %ymm2    # ymm2 = val * x[col]
    vaddpd %ymm2, %ymm0, %ymm0    # accumulate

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
    vhaddpd %ymm0, %ymm0, %ymm0      # [a+b, a+b, c+d, c+d]
    vextractf128 %xmm2, %ymm0, 0     # xmm2 = [a+b, a+b]
    vextractf128 %xmm3, %ymm0, 1     # xmm3 = [c+d, c+d]
    addpd    %xmm3, %xmm2            # xmm2 = [a+b+c+d, a+b+c+d]
    addsd    %xmm1, %xmm2            # add scalar tail
    movsd    %xmm2, (%r11,%rcx,8)   # y[i] = sum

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
