    .text
    .globl  trmm
    .type   trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha
    # %rdx = A
    # %rcx = B

    movq    %rdi, %rbx          # m
    movq    %rsi, %r12          # n

    # Precompute strides
    movq    %r12, %r8
    shlq    $3, %r8             # r8 = n*8 (B row stride in bytes)
    movq    %rbx, %r9
    shlq    $3, %r9             # r9 = m*8 (A row stride in bytes)

    # Broadcast alpha to vector
    vbroadcastsd %xmm0, %ymm0

    # Process full 4-column chunks of B
    movq    %r12, %r10
    shrq    $2, %r10            # r10 = n_vec = n/4
    movq    %r10, %r15          # r15 = chunk counter

    xorq    %r13, %r13          # r13 = chunk index c = 0
.Lchunk_loop:
    testq   %r15, %r15
    jz      .Lremainder

    # Base offset for this chunk: c*4 columns = c*32 bytes
    movq    %r13, %rax
    shlq    $5, %rax            # c*32
    movq    %rcx, %r14
    addq    %rax, %r14          # r14 = B + c*4 columns (base pointer for chunk)

    # Row loop: i from m-1 down to 0
    movq    %rbx, %r11
    decq    %r11                # i = m-1
.Lrow_loop:
    # Compute pointer to B[i][chunk*4] = r14 + i*n*8
    movq    %r11, %rax
    imulq   %r8, %rax
    addq    %r14, %rax
    movq    %rax, %r13          # save B_i pointer

    # Initialize sum vector with B[i][chunk*4..chunk*4+3]
    vmovupd (%r13), %ymm1

    # Inner loop over k from i+1 to m-1
    movq    %r11, %rax
    incq    %rax                # k = i+1
    cmpq    %rbx, %rax
    jge     .Lrow_done

    # Compute pointer to A[k][i] = A + k*m + i
    movq    %rax, %rbp
    imulq   %rbx, %rbp
    addq    %r11, %rbp
    shlq    $3, %rbp
    addq    %rdx, %rbp          # rbp = A[k][i] (k=i+1 initially)

    # Compute pointer to B[k][chunk*4] = rcx + k*n*8 + c*32
    movq    %rax, %rsi
    imulq   %r8, %rsi
    movq    %r13, %rdi
    subq    %rcx, %rdi          # rdi = (i*n*8 + c*32)
    addq    %rdi, %rsi
    addq    %rcx, %rsi          # rsi = B[k][chunk*4] (k=i+1)

    # Continue with k = i+1 already, then loop k = i+2 .. m-1
    movq    %rax, %r10          # r10 = k = i+1
.Linner:
    vbroadcastsd (%rbp), %ymm3  # a = A[k][i]
    vmovupd (%rsi), %ymm4       # B[k][chunk*4..chunk*4+3]
    vfmadd231pd %ymm3, %ymm4, %ymm1

    # Advance to next k
    incq    %r10
    cmpq    %rbx, %r10
    jge     .Lrow_done

    addq    %r9, %rbp           # A pointer advances by m*8 (row-major)
    addq    %r8, %rsi           # B pointer advances by n*8
    jmp     .Linner

.Lrow_done:
    # Multiply sum by alpha and store
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13)

    # Next row i
    decq    %r11
    jns     .Lrow_loop

    # Next chunk
    incq    %r13
    decq    %r15
    jmp     .Lchunk_loop

.Lremainder:
    # Scalar remainder for columns where n % 4 != 0
    movq    %r12, %rax
    andq    $3, %rax
    jz      .Ldone

    movq    %r12, %r10
    subq    %rax, %r10          # start_col = n_vec*4

.Lcol_rem:
    # For each remaining column j = start_col .. n-1
    movq    %r10, %r14          # j = start_col

.Lcol_body:
    # Process column j for all rows i from m-1 down to 0
    movq    %rbx, %r11
    decq    %r11                # i = m-1
.Lrow_rem:
    # Compute offset for B[i*n + j]
    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %r14, %rax
    shlq    $3, %rax
    movq    %rcx, %r13
    addq    %rax, %r13          # r13 = &B[i][j]

    movsd   (%r13), %xmm1       # sum = B[i][j] (diagonal contribution)

    # Inner loop over k from i+1 to m-1
    movq    %r11, %rbp
    incq    %rbp                # k = i+1
    cmpq    %rbx, %rbp
    jge     .Lrow_rem_done

    # Compute pointer to A[k][i]
    movq    %rbp, %rax
    imulq   %rbx, %rax
    addq    %r11, %rax
    shlq    $3, %rax
    addq    %rdx, %rax          # rax = &A[k][i]

    # Compute pointer to B[k*n + j]
    movq    %rbp, %rsi
    imulq   %r12, %rsi
    addq    %r14, %rsi
    shlq    $3, %rsi
    addq    %rcx, %rsi          # rsi = &B[k][j]

.Linner_rem:
    movsd   (%rax), %xmm2       # a = A[k][i]
    movsd   (%rsi), %xmm3       # b = B[k][j]
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    # Advance to next k
    addq    %r9, %rax           # A pointer advances by m*8
    addq    %r8, %rsi           # B pointer advances by n*8
    incq    %rbp
    cmpq    %rbx, %rbp
    jl      .Linner_rem

.Lrow_rem_done:
    # Multiply sum by alpha
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13)       # store back to B[i][j]

    # Next row i
    decq    %r11
    jns     .Lrow_rem

    # Next column j
    incq    %r14
    cmpq    %r12, %r14
    jl      .Lcol_body

.Ldone:
    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   trmm, .-trmm
