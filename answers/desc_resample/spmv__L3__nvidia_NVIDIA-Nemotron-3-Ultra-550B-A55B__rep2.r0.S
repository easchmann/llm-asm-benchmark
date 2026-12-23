# Sparse matrix-vector multiplication (CSR format) using AVX2 gather
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)

.section .text
.globl spmv
.type spmv, @function
spmv:
    pushq   %rbx                    # save callee-saved register used as temporary

    # Load 7th argument (y) from stack (8 bytes return address + 8 bytes saved rbx)
    movq    16(%rsp), %r10          # r10 = y (output vector pointer)

    movq    %rdi, %r11              # r11 = nrows (row counter)
    # rdx = rowptr (will be used as running pointer)
    # rcx = col
    # r8  = val
    # r9  = x
    # r10 = y
    # r11 = nrows

.loop_row:
    testq   %r11, %r11
    jz      .done

    movq    (%rdx), %rsi            # rsi = rowptr[i]   (start index)
    movq    8(%rdx), %rdi           # rdi = rowptr[i+1] (end index)
    addq    $8, %rdx                # advance rowptr pointer for next row

    # Initialize accumulators
    vxorpd  %ymm3, %ymm3, %ymm3     # vector accumulator (4 doubles)
    vxorpd  %xmm5, %xmm5, %xmm5     # scalar accumulator

    # Vectorized loop (process 4 elements per iteration)
    movq    %rdi, %rax
    subq    %rsi, %rax              # rax = len = end - start
    shrq    $2, %rax                # rax = number of 4-element chunks
    jz      .scalar_part

.vec_loop:
    vpcmpeqq %ymm4, %ymm4, %ymm4    # set mask to all ones (for gather)
    vmovdqu (%rcx,%rsi,8), %ymm0    # load 4 column indices (64-bit each)
    vgatherdpd %ymm4, (%r9,%ymm0,8), %ymm1  # gather 4 x values
    vmovupd (%r8,%rsi,8), %ymm2     # load 4 val elements (contiguous)
    vmulpd  %ymm2, %ymm1, %ymm1     # multiply val * x
    vaddpd  %ymm1, %ymm3, %ymm3     # accumulate
    addq    $4, %rsi                # advance index by 4
    decq    %rax
    jnz     .vec_loop

.scalar_part:
    # Handle remainder elements (0-3)
    movq    %rdi, %rax
    subq    %rsi, %rax              # rax = remainder count
    jz      .hsum

.scalar_loop:
    movq    (%rcx,%rsi,8), %rbx     # rbx = col[rsi]
    movsd   (%r9,%rbx,8), %xmm0     # xmm0 = x[col[rsi]]
    mulsd   (%r8,%rsi,8), %xmm0     # xmm0 *= val[rsi]
    addsd   %xmm0, %xmm5            # scalar accumulator
    incq    %rsi
    decq    %rax
    jnz     .scalar_loop

.hsum:
    # Horizontal sum of vector accumulator (ymm3) into xmm0
    vextractf128 $1, %ymm3, %xmm0   # high 128 bits
    vaddpd  %xmm3, %xmm0, %xmm0     # add low and high
    vhaddpd %xmm0, %xmm0, %xmm0     # hadd adjacent pairs -> sum in low element
    addsd   %xmm0, %xmm5            # add vector sum to scalar accumulator

    # Store result
    movsd   %xmm5, (%r10)
    addq    $8, %r10                # advance y pointer

    decq    %r11
    jmp     .loop_row

.done:
    popq    %rbx
    ret

.size spmv, .-spmv
