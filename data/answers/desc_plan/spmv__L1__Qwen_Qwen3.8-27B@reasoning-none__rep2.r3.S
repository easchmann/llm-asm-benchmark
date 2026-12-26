.file   "spmv.s"
.globl  spmv
.type   spmv, @function

spmv:
    # Prologue: save frame pointer and callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # Save arguments to callee-saved registers
    movq    %rdi, %r14      # r14 = nrows
    movq    %rdx, %r15      # r15 = rowptr
    movq    %rcx, %rbx      # rbx = col
    movq    %r8,  %r12      # r12 = val
    movq    %r9,  %r13      # r13 = x
    movq    56(%rsp), %r11  # r11 = y

    # Outer loop: for i = 0 to nrows-1
    movq    $0, %r10        # r10 = i (row index)

.Lrow_loop:
    cmpq    %r10, %r14
    jge     .Ldone

    # Load rowptr[i] and rowptr[i+1]
    movq    (%r15, %r10, 8), %rax   # rax = start = rowptr[i]
    movq    8(%r15, %r10, 8), %rcx  # rcx = end   = rowptr[i+1]

    # count = end - start
    subq    %rax, %rcx              # rcx = count = end - start

    # If count == 0, y[i] = 0
    cmpq    $0, %rcx
    je      .Lstore_zero

    # Initialize vector accumulator to zero
    vpxor   %ymm4, %ymm4, %ymm4     # ymm4 = 0.0

    # Vector loop: process 4 elements at a time
    movq    %rcx, %rdx
    shrq    $2, %rdx                  # rdx = vec_count = count / 4
    andq    $3, %rcx                  # rcx = rem = count % 4

    # byte offset into col and val arrays (relative to base)
    movq    %rax, %rsi                # rsi = start_byte_offset = rax * 8
    shlq    $3, %rsi

    # Vector loop
    testq   %rdx, %rdx
    jz      .Lvec_done                # If vec_count == 0, skip

.Lvec_loop:
    # Load 4 long indices from col
    vmovdqu (%rbx, %rsi), %ymm0       # ymm0 = [col[start+0..3]]

    # Convert indices to byte offsets: index * 8
    vpsllq  $3, %ymm0, %ymm0

    # Gather 4 doubles from x
    vpgatherqpd %ymm0, (%r13), %ymm1  # ymm1 = [x[col[...]]]

    # Load 4 double values from val
    vmovupd (%r12, %rsi), %ymm2       # ymm2 = [val[start+0..3]]

    # Multiply
    vmulpd  %ymm1, %ymm2, %ymm3

    # Accumulate
    vaddpd  %ymm3, %ymm4, %ymm4

    # Advance by 32 bytes
    addq    $32, %rsi

    decq    %rdx
    jnz     .Lvec_loop

.Lvec_done:
    # Handle remainder: rcx elements (0 to 3)
    # Scalar accumulator in %xmm0
    vpxor   %xmm0, %xmm0, %xmm0

.Lscalar_loop:
    jz      .Lscalar_done

    # Load col index
    movq    (%rbx, %rsi), %rax        # rax = col index

    # Load x[col_index]
    movsd   (%r13, %rax, 8), %xmm1    # xmm1 = x[col_index]

    # Load val
    movsd   (%r12, %rsi), %xmm2       # xmm2 = val[current]

    # Multiply and add
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    # Advance by 8 bytes
    addq    $8, %rsi

    decq    %rcx
    jmp     .Lscalar_loop

.Lscalar_done:
    # Combine scalar remainder with vector accumulator
    # vaddsd adds scalar to the first element of the vector
    vaddsd  %xmm0, %ymm4, %ymm4

    # Reduce ymm4 to scalar
    vextractf128 $1, %ymm4, %xmm1     # xmm1 = high 128 bits [s2, s3]
    vextractf128 $0, %ymm4, %xmm2     # xmm2 = low  128 bits [s0, s1]

    # Add the two halves
    vaddpd  %xmm1, %xmm2, %xmm2       # xmm2 = [s0+s2, s1+s3]

    # Reduce [a, b] to a+b
    vunpckhpd %xmm2, %xmm2, %xmm1     # xmm1 = [b, b]
    vaddpd  %xmm1, %xmm2, %xmm2       # xmm2 = [a+b, a+b]

    # Store to y[i]
    movsd   %xmm2, (%r11, %r10, 8)    # y[i] = sum

    # Next row
    incq    %r10
    vzeroupper
    jmp     .Lrow_loop

.Lstore_zero:
    # y[i] = 0.0
    vpxor   %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r11, %r10, 8)
    incq    %r10
    vzeroupper
    jmp     .Lrow_loop

.Ldone:
    # Epilogue
    addq    $40, %rsp
    popq    %rbp
    ret

    .size spmv, .-spmv
