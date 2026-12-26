    .text
    .globl atax

atax:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # x
    movq %r8, %rbx           # y
    movq %r9, %rbp           # tmp

    # Zero y[0..n-1]
    xorq %rax, %rax
    movq %r13, %rcx          # loop counter = n
    testq %rcx, %rcx
    jz .Lzero_done
.Lzero_loop:
    movsd %xmm0, (%rbx,%rax,8)
    incq %rax
    decq %rcx
    jnz .Lzero_loop
.Lzero_done:

    # Compute row_stride_bytes = n * 8
    movq %r13, %rdx
    shlq $3, %rdx            # rdx = n*8

    # Outer loop: for (i = 0; i < m; i++)
    xorq %rsi, %rsi          # i = 0
.Louter_loop:
    cmpq %r12, %rsi
    jge .Louter_done

    # row_ptr = A + i*row_stride_bytes
    movq %r14, %rdi
    movq %rsi, %rax
    imulq %rdx, %rax
    addq %rax, %rdi          # rdi = current row pointer

    # --- First inner loop: compute tmp[i] = sum_j A[i*n+j] * x[j] ---
    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator = 0
    xorq %rcx, %rcx          # j = 0
    movq %r13, %r10
    andq $-4, %r10           # vector loop count, n - (n%4)
    jz .Ldot_scalar_tail

.Ldot_vector_loop:
    vmovupd (%rdi,%rcx,8), %ymm1
    vmovupd (%r15,%rcx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    cmpq %r10, %rcx
    jl .Ldot_vector_loop

.Ldot_scalar_tail:
    movq %r13, %r10
    andq $3, %r10            # tail count = n % 4
    jz .Ldot_done_tail

.Ldot_scalar_loop:
    movsd (%rdi,%rcx,8), %xmm1
    movsd (%r15,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    decq %r10
    jnz .Ldot_scalar_loop

.Ldot_done_tail:
    # Horizontal sum of %ymm0 into %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Store tmp[i]
    movq %rbp, %rax
    movq %rsi, %rcx
    imulq $8, %rcx, %rcx
    movsd %xmm0, (%rax,%rcx)
    
    # Preserve tmp[i] value for later use
    vmovsd %xmm0, %xmm3, %xmm3   # keep tmp[i] in xmm3

    # --- Second inner loop: y[j] += A[i*n+j] * tmp[i] ---
    vbroadcastsd %xmm3, %ymm3   # broadcast tmp[i]

    xorq %rcx, %rcx          # j = 0
    movq %r13, %r10
    andq $-4, %r10
    jz .Lupdate_scalar_tail

.Lupdate_vector_loop:
    vmovupd (%rbx,%rcx,8), %ymm4
    vmovupd (%rdi,%rcx,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%rcx,8)
    addq $4, %rcx
    cmpq %r10, %rcx
    jl .Lupdate_vector_loop

.Lupdate_scalar_tail:
    movq %r13, %r10
    andq $3, %r10
    jz .Lupdate_done_tail

.Lupdate_scalar_loop:
    movsd (%rbx,%rcx,8), %xmm4
    movsd (%rdi,%rcx,8), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%rbx,%rcx,8)
    incq %rcx
    decq %r10
    jnz .Lupdate_scalar_loop

.Lupdate_done_tail:
    # Next i
    incq %rsi
    jmp .Louter_loop

.Louter_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
