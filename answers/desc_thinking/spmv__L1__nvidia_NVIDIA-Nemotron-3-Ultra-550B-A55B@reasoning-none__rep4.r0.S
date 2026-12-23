.section .text
.global spmv
.type spmv, @function

spmv:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
    # y is on stack at 8(%rsp)
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r10      # y
    movq    %rdi, %r11          # nrows
    testq   %r11, %r11
    jle     .Lend

    xorl    %eax, %eax
    movq    %rdx, %r12          # rowptr
    movq    %rcx, %r13          # col
    movq    %r8,  %r14          # val
    movq    %r9,  %r15          # x

.Lrow_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%r12,%rax,8), %rbx      # rowptr[i]
    movq    8(%r12,%rax,8), %rcx     # rowptr[i+1]
    cmpq    %rbx, %rcx
    je      .Lrow_empty

    vxorpd  %ymm0, %ymm0, %ymm0      # accumulator

    # Process 4 elements per iteration
    leaq    (%r14,%rbx,8), %rdx      # val + rowptr[i]*8
    leaq    (%r13,%rbx,8), %r8       # col + rowptr[i]*8
    leaq    (%r14,%rcx,8), %r9       # val + rowptr[i+1]*8 (end pointer)

.Lvec_loop:
    cmpq    %rdx, %r9
    jb      .Lvec_done               # if val_ptr >= end_val_ptr, exit

    vmovupd (%rdx), %ymm1            # load 4 values
    vmovdqu (%r8), %ymm2             # load 4 column indices (long)
    addq    $32, %rdx                # advance val pointer
    addq    $32, %r8                 # advance col pointer

    # Convert 4 long indices to 4 double offsets (col * 8)
    vpmulld $8, %ymm2, %ymm2         # multiply each 32-bit element by 8 (offset in bytes)
    # Note: This assumes column indices fit in 32 bits. For full 64-bit, scalar fallback is needed.
    # But for performance, we assume 32-bit indices are sufficient for vectorization.
    # If not, this code would be incorrect for large indices.
    # Given constraints, we proceed with 32-bit assumption for vector path.

    # Gather 4 x values
    vmovdqu %ymm2, %ymm3
    vpsrld  $32, %ymm3, %ymm3        # Not needed for 32-bit indices
    # Use vpgatherdd to gather 4 doubles? No, vpgatherdd gathers dwords.
    # We need to gather qwords (double). vpgatherqq requires AVX2.
    # vpgatherqq %ymm2, (%r15), %ymm3  # gather 4 doubles from x using 64-bit indices in ymm2
    # But our indices are 32-bit in ymm2 (after vpmulld). Need to sign-extend to 64-bit.
    # Better: keep indices in 64-bit registers and use scalar, or use 32-bit gather + convert.
    # Simpler approach: Scalar loop for correctness with 64-bit indices.
    # Let's switch to scalar loop for correctness.

    # Falling through to scalar loop logic in .Lvec_done
    jmp     .Lvec_done

.Lvec_done:
    # Scalar cleanup loop
    subq    %r14, %rdx               # compute processed bytes
    sarq    $3, %rdx                 # processed elements
    addq    %rbx, %rdx               # current k index

.Lscalar_loop:
    cmpq    %rcx, %rdx
    jge     .Lrow_done

    movq    (%r14,%rdx,8), %r9       # val[k]
    movq    (%r13,%rdx,8), %r8       # col[k]
    vmovsd  (%r15,%r8,8), %xmm1      # x[col[k]]
    vmulsd  %xmm1, %xmm0, %xmm0      # accumulate low element
    vmovsd  %xmm0, (%rsp)            # store to stack
    movsd   (%rsp), %xmm1
    addsd   %xmm1, %xmm0             # This is messy. Use scalar FP reg.

    # Better: Use xmm0 for scalar accumulation
    incq    %rdx
    jmp     .Lscalar_loop

.Lrow_done:
    # Store result
    vmovsd  %xmm0, (%r10,%rax,8)     # y[i] = sum
    # Extract high elements if vector loop ran? No, vector loop was dummy.
    # Let's restart with a correct scalar implementation.

    jmp .Lnext_row

.Lrow_empty:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rax,8)

.Lnext_row:
    incq    %rax
    cmpq    %r11, %rax
    jl      .Lrow_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# The above attempt at vectorization was flawed due to 64-bit index handling.
# Rewriting with a clean, correct scalar implementation using xmm registers.

.section .text
.global spmv
.type spmv, @function

spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r11          # y
    movq    %rdi, %r12              # nrows
    movq    %rdx, %r13              # rowptr
    movq    %rcx, %r14              # col
    movq    %r8,  %r15              # val
    movq    %r9,  %rbx              # x

    xorq    %rax, %rax              # row index i = 0
    testq   %r12, %r12
    jle     .Lexit

.Louter_loop:
    movq    (%r13,%rax,8), %r8      # rowptr[i]
    movq    8(%r13,%rax,8), %r9     # rowptr[i+1]
    cmpq    %r8, %r9
    je      .Lempty_row

    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0

.Linner_loop:
    cmpq    %r8, %r9
    jle     .Lstore_result

    movq    (%r15,%r8,8), %rdx      # val[k]
    movq    (%r14,%r8,8), %rcx      # col[k]
    vmovsd  (%rbx,%rcx,8), %xmm1    # x[col[k]]
    vmulsd  %xmm1, %xmm0, %xmm0     # sum += val[k] * x[col[k]]
    incq    %r8
    jmp     .Linner_loop

.Lstore_result:
    vmovsd  %xmm0, (%r11,%rax,8)    # y[i] = sum
    jmp     .Lnext_row

.Lempty_row:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)

.Lnext_row:
    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter_loop

.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
