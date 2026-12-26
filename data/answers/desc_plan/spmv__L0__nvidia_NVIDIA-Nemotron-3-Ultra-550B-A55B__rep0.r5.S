.text
.globl spmv
.type spmv, @function

spmv:
    # Prologue: save callee-saved registers and load 7th argument (y)
    mov     8(%rsp), %r10          # y (7th arg) before pushes
    push    %rbx
    push    %r12
    mov     %rdx, %r12             # R12 = rowptr base (callee-saved)

    # Initialize all-ones mask for vgatherdpd (YMM5)
    vpcmpeqd %ymm5, %ymm5, %ymm5   # YMM5 = all bits 1 (mask for gather)

    # Outer loop over rows: i in RSI (0 .. nrows-1)
    xor     %rsi, %rsi             # i = 0
.L_outer_loop:
    cmp     %rdi, %rsi
    jge     .L_outer_done

    # Load start = rowptr[i], end = rowptr[i+1]
    mov     (%r12, %rsi, 8), %rax  # RAX = start
    mov     8(%r12, %rsi, 8), %rdx # RDX = end

    cmp     %rax, %rdx
    je      .L_empty_row           # empty row

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0    # YMM0 = 0 (vector accumulator)
    vxorpd  %xmm4, %xmm4, %xmm4    # XMM4 = 0 (scalar remainder)

    # Vector loop limit: process 4 elements at a time while (rax <= end-4)
    lea     -4(%rdx), %rbx         # RBX = end - 4

.L_vector_loop:
    cmp     %rbx, %rax
    jg      .L_scalar_loop         # rax > end-4 -> less than 4 elements left

    # Load 4 column indices (col[k..k+3]) into YMM3
    vmovdqu (%rcx, %rax, 8), %ymm3

    # Set up mask in YMM2 (destination for gather) from permanent mask YMM5
    vmovdqa %ymm5, %ymm2

    # Gather 4 x values: x[col] with scale 8 (64-bit indices)
    # AVX2 syntax: vgatherdpd (base, vector_index, scale), dest
    # dest (YMM2) provides mask (high bit of each 64-bit lane) and receives result
    vgatherdpd (%r9, %ymm3, 8), %ymm2

    # Load 4 val elements into YMM1
    vmovupd (%r8, %rax, 8), %ymm1

    # Multiply val * x
    vmulpd  %ymm2, %ymm1, %ymm1

    # Accumulate
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %rax
    jmp     .L_vector_loop

.L_scalar_loop:
    cmp     %rdx, %rax
    jge     .L_reduce

    # Scalar processing for remainder elements
    mov     (%rcx, %rax, 8), %r11      # col[k]
    vmovsd  (%r8, %rax, 8), %xmm1      # val[k]
    vmovsd  (%r9, %r11, 8), %xmm2      # x[col[k]]
    vmulsd  %xmm2, %xmm1, %xmm1        # val * x
    vaddsd  %xmm1, %xmm4, %xmm4        # scalar accumulator
    inc     %rax
    jmp     .L_scalar_loop

.L_reduce:
    # Horizontal reduction of YMM0 (4 doubles) to scalar in XMM0
    vextractf128 $1, %ymm0, %xmm5      # high 128 bits
    vaddpd  %xmm5, %xmm0, %xmm0        # add high to low
    vpermilpd $1, %xmm0, %xmm5         # swap the two doubles in low 128
    vaddsd  %xmm5, %xmm0, %xmm0        # sum of 4 elements in XMM0

    # Add scalar remainder
    vaddsd  %xmm4, %xmm0, %xmm0

    # Store result y[i] = sum
    vmovsd  %xmm0, (%r10, %rsi, 8)

    inc     %rsi
    jmp     .L_outer_loop

.L_empty_row:
    # Store 0.0 for empty row
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10, %rsi, 8)
    inc     %rsi
    jmp     .L_outer_loop

.L_outer_done:
    # Epilogue
    pop     %r12
    pop     %rbx
    ret

.size spmv, .-spmv
