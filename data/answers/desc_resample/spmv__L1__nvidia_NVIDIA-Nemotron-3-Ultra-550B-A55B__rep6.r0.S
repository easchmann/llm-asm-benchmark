.section .text
.globl spmv
.type spmv, @function
.align 16
spmv:
    pushq   %rbx                    # save callee-saved rbx
    movq    %rdi, %rbx              # rbx = nrows
    movq    16(%rsp), %r11          # r11 = y (7th argument, after return address and saved rbx)

    # Arguments:
    # rdi = nrows (now in rbx)
    # rsi = ncols (unused in computation)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # r11 = y
    xorq    %rax, %rax              # rax = row index i = 0

.Lrow_loop:
    cmpq    %rbx, %rax
    jge     .Ldone                  # if i >= nrows, exit

    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx, %rax, 8), %r10   # r10 = start = rowptr[i]
    movq    8(%rdx, %rax, 8), %rsi  # rsi = end   = rowptr[i+1]
    subq    %r10, %rsi              # rsi = nnz = end - start
    jz      .Lzero_row              # if nnz == 0, y[i] = 0

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = vector sum (4 doubles)
    vxorpd  %xmm4, %xmm4, %xmm4     # xmm4 = scalar sum

    movq    %r10, %rdi              # rdi = current index k = start

.Lvec_loop:
    cmpq    $4, %rsi
    jl      .Ltail                  # if remaining < 4, go to tail

    # Load 4 column indices (col[k..k+3])
    vmovdqu (%rcx, %rdi, 8), %ymm1
    # Gather 4 x values: x[col[k..k+3]]
    vgatherdpd (%r9, %ymm1, 8), %ymm2
    # Load 4 matrix values: val[k..k+3]
    vmovupd (%r8, %rdi, 8), %ymm3
    # Multiply: val * x
    vmulpd  %ymm3, %ymm2, %ymm2
    # Accumulate
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $4, %rdi                # k += 4
    subq    $4, %rsi                # nnz -= 4
    jmp     .Lvec_loop

.Ltail:
    testq   %rsi, %rsi
    jz      .Lhoriz_sum             # no tail elements

.Lscalar_loop:
    movq    (%rcx, %rdi, 8), %r10   # r10 = col[k] (reuse r10 as temporary)
    movsd   (%r9, %r10, 8), %xmm5   # xmm5 = x[col[k]]
    mulsd   (%r8, %rdi, 8), %xmm5   # xmm5 *= val[k]
    addsd   %xmm5, %xmm4            # scalar sum += xmm5
    addq    $1, %rdi
    decq    %rsi
    jnz     .Lscalar_loop

.Lhoriz_sum:
    # Horizontal sum of ymm0 into xmm0, then add to xmm4
    vextractf128 $1, %ymm0, %xmm5   # high 128 bits
    vaddpd  %xmm5, %xmm0, %xmm0     # add low and high halves
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add within xmm0
    addsd   %xmm0, %xmm4            # add to scalar sum

    # Store result y[i]
    movsd   %xmm4, (%r11, %rax, 8)
    jmp     .Lnext_row

.Lzero_row:
    # nnz == 0: y[i] = 0
    vxorpd  %xmm4, %xmm4, %xmm4
    movsd   %xmm4, (%r11, %rax, 8)

.Lnext_row:
    incq    %rax
    jmp     .Lrow_loop

.Ldone:
    popq    %rbx
    ret

.size spmv, .-spmv
