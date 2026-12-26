.text
.globl spmv
.type spmv, @function
spmv:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Register assignment (System V ABI):
    # RDI = nrows, RSI = ncols (unused), RDX = rowptr, RCX = col
    # R8  = val, R9 = x, [RSP+56] = y (after 6 pushes)
    movq %rdi, %rbx        # nrows (callee-saved)
    movq %rdx, %r12        # rowptr base
    movq %rcx, %r13        # col base
    movq %r8, %r14         # val base
    movq %r9, %r15         # x base
    movq 56(%rsp), %r10    # y base

    xorl %esi, %esi        # row index i = 0

.L_row_loop:
    cmpq %rbx, %rsi
    jge .L_end

    # Load rowptr[i] and rowptr[i+1]
    movq (%r12,%rsi,8), %rax     # rowptr[i]
    movq 8(%r12,%rsi,8), %rdx    # rowptr[i+1]

    # Empty row?
    cmpq %rax, %rdx
    je .L_zero_row

    # Inner loop initialization
    movq %rax, %rcx              # k = rowptr[i]
    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator (4 doubles)
    vxorpd %xmm5, %xmm5, %xmm5   # scalar accumulator for remainder

.L_vec_loop:
    # Process 4 nonzeros at a time while (rcx + 4 <= rdx)
    leaq 4(%rcx), %r8
    cmpq %rdx, %r8
    ja .L_scalar_loop

    # Load 4 column indices (64-bit each)
    vmovdqu (%r13,%rcx,8), %ymm1
    # Set mask in ymm2 (all 1s) for gather
    vpcmpeqq %ymm2, %ymm2, %ymm2
    # Gather 4 x[col[k]] values (AVX2 vgatherqpd)
    vgatherqpd (%r15, %ymm1, 8), %ymm2
    # Load 4 val elements
    vmovupd (%r14,%rcx,8), %ymm3
    # Multiply val * x
    vmulpd %ymm3, %ymm2, %ymm2
    # Accumulate
    vaddpd %ymm2, %ymm0, %ymm0

    addq $4, %rcx
    jmp .L_vec_loop

.L_scalar_loop:
    # Remainder 0..3 elements
    cmpq %rdx, %rcx
    jge .L_hsum

    movq (%r13,%rcx,8), %r8          # col[k]
    vmovsd (%r14,%rcx,8), %xmm6      # val[k]
    vmovsd (%r15,%r8,8), %xmm7       # x[col[k]]
    vmulsd %xmm7, %xmm6, %xmm6       # val[k] * x[col[k]]
    vaddsd %xmm6, %xmm5, %xmm5       # scalar accumulate

    incq %rcx
    jmp .L_scalar_loop

.L_hsum:
    # Horizontal sum of 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0      # sum in xmm0[0]

    # Add scalar remainder
    vaddsd %xmm5, %xmm0, %xmm0

    # Store y[i]
    vmovsd %xmm0, (%r10,%rsi,8)
    jmp .L_next_row

.L_zero_row:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rsi,8)

.L_next_row:
    incq %rsi
    jmp .L_row_loop

.L_end:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size spmv, .-spmv
