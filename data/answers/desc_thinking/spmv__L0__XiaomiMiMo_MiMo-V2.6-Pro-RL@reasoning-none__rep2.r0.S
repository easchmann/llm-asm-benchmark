    .globl spmv
    .text
spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # Arguments:
    #   rdi = nrows
    #   rsi = ncols  (unused)
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   8(%rsp) after pushes = y  (original stack offset 8 + 24 = 32)

    movq    %rdi, %r11          # r11 = nrows (row counter limit)
    xorl    %eax, %eax          # i = 0

.row_loop:
    cmpq    %r11, %rax
    jge     .done

    movq    (%rdx, %rax, 8), %rbx   # k = rowptr[i]
    movq    8(%rdx, %rax, 8), %r12  # kend = rowptr[i+1]

    vpxor   %ymm0, %ymm0, %ymm0     # acc = 0.0

    cmpq    %rbx, %r12
    jle     .store_row              # empty row

    movq    %rcx, %r13
    imulq   $8, %r13                # r13 = &col[0] offset base? Not needed.
    # Simpler: just use scaled indices directly.

    # Check if loop length >= 4 for vectorization
    movq    %r12, %r10
    subq    %rbx, %r10              # r10 = kend - k
    cmpq    $4, %r10
    jl      .scalar_loop

    # Vectorized loop (process 4 elements at a time)
    # Prepare indices in ymm (sign-extended from 32-bit? No, col is long -> 64-bit)
    # AVX2 gather requires index vector of same width as data. For double (64-bit),
    # index vector must be signed 64-bit integers.
    
.vec_loop:
    cmpq    $3, %r10
    jl      .scalar_remaining

    # Load 4 column indices
    vmovdqu (%rcx, %rbx, 8), %ymm1      # ymm1 = col[k..k+3] (4 x 64-bit)
    
    # Gather 4 doubles x[col[k..k+3]] -> ymm2
    # indices: k   k+1  k+2  k+3 in ymm1
    vpgatherqq %ymm2, (%r9, %ymm1, 8), %ymm3
    # (ymm3 is used as mask accumulator; must be all-ones or anything nonzero for entries extracted. 
    #  Correct syntax: vpgatherqq dst, (base, index, scale), mask
    #  AT&T: vpgatherqq %ymm3, (%r9, %ymm1, 8), %ymm2
    
    vpgatherqq %ymm3, (%r9, %ymm1, 8), %ymm2

    vmovupd (%r8, %rbx, 8), %ymm4      # val[k..k+3]
    vmulpd  %ymm2, %ymm4, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0        # acc += val * x[col]

    addq    $4, %rbx
    subq    $4, %r10
    jmp     .vec_loop

.scalar_remaining:
    cmpq    %rbx, %r12
    jle     .store_row

.scalar_loop:
    movslq  (%rcx, %rbx, 8), %r13      # Actually col is long -> movq
    # Fix: col is long (64-bit)
    movq    (%rcx, %rbx, 8), %r13
    movsd   (%r8, %rbx, 8), %xmm1
    mulsd   (%r9, %r13, 8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rbx
    cmpq    %rbx, %r12
    jg      .scalar_loop

.store_row:
    movq    32(%rsp), %r10          # y pointer
    vhaddpd %ymm0, %ymm0, %ymm1     # Sum 4 elements in ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    # xmm0 now has sum of first two groups. Need sum of all 4.
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    movsd   %xmm0, (%r10, %rax, 8)  # y[i] = s

    incq    %rax
    jmp     .row_loop

.done:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
