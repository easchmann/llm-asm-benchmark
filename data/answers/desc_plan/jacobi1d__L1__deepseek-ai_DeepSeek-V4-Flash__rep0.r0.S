    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    # Precompute 1/3 in %xmm3 and broadcast to %ymm3
    mov $0x3FD5555555555555, %rax   # double 1/3 (bit pattern)
    movq %rax, %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Scalar version of 1/3 in %xmm4
    movq %rax, %xmm4

    # Compute vector count = (n-2) / 4
    movq %r13, %rax
    subq $2, %rax            # n-2
    movq %rax, %rcx
    shrq $2, %rcx            # /4
    leaq (%rcx,%rcx,4), %rcx # *4 ? No: we need *4; better: imulq $4, %rcx
    imulq $4, %rcx           # vector_end = (n-2) & ~3
    # %rcx = number of elements processed in vector loop

    # Tail start index (1-based) = vector_end + 1
    leaq 1(%rcx), %r8        # tail first index (element index)

    # Outer loop over tsteps
.Louter:
    # Pass 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3, i=1..n-2
    # Vector loop: offsets 8..(vector_end*8) step 32
    movq %r14, %rax          # A base
    movq %r15, %rbx          # B base
    movq $8, %rdx            # offset = 8 (i=1)
    movq %rcx, %r9           # vector count in elements
    testq %r9, %r9
    jz .Lpass1_tail

.Lpass1_vec:
    vmovupd (%rax,%rdx), %ymm0   # A[i-1]
    vmovupd 8(%rax,%rdx), %ymm1  # A[i]
    vmovupd 16(%rax,%rdx), %ymm2 # A[i+1]
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm0, %ymm2, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rdx)   # B[i]
    addq $32, %rdx
    subq $4, %r9
    jnz .Lpass1_vec

.Lpass1_tail:
    # Scalar tail from %r8 to n-2
    movq %r8, %r9           # i = tail_first_index
    cmpq %r13, %r9
    jge .Lpass2               # if i >= n-1? Actually n-2 +1 = n-1, so condition i >= n-1

.Lpass1_scalar:
    # compute index i
    # A[i-1] = A[i-1], A[i], A[i+1]
    leaq -1(%r9), %rax       # i-1
    leaq 1(%r9), %rbx        # i+1
    movsd (%r14,%rax,8), %xmm0   # A[i-1]
    addsd (%r14,%r9,8), %xmm0    # +A[i]
    addsd (%r14,%rbx,8), %xmm0   # +A[i+1]
    mulsd %xmm4, %xmm0
    movsd %xmm0, (%r15,%r9,8)    # B[i]
    incq %r9
    leaq -1(%r13), %rax      # n-1
    cmpq %rax, %r9
    jl .Lpass1_scalar        # while i < n-1 (since n-2 inclusive => i < n-1)

.Lpass2:
    # Pass 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3, i=1..n-2
    # Vector loop
    movq %r15, %rax          # B base
    movq %r14, %rbx          # A base
    movq $8, %rdx            # offset
    movq %rcx, %r9
    testq %r9, %r9
    jz .Lpass2_tail

.Lpass2_vec:
    vmovupd (%rax,%rdx), %ymm0   # B[i-1]
    vmovupd 8(%rax,%rdx), %ymm1  # B[i]
    vmovupd 16(%rax,%rdx), %ymm2 # B[i+1]
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm0, %ymm2, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rdx)   # A[i]
    addq $32, %rdx
    subq $4, %r9
    jnz .Lpass2_vec

.Lpass2_tail:
    movq %r8, %r9
    cmpq %r13, %r9
    jge .Louter_done

.Lpass2_scalar:
    leaq -1(%r9), %rax
    leaq 1(%r9), %rbx
    movsd (%r15,%rax,8), %xmm0
    addsd (%r15,%r9,8), %xmm0
    addsd (%r15,%rbx,8), %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, (%r14,%r9,8)
    incq %r9
    leaq -1(%r13), %rax
    cmpq %rax, %r9
    jl .Lpass2_scalar

.Louter_done:
    decq %r12
    jnz .Louter

    # Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size jacobi1d, .-jacobi1d
