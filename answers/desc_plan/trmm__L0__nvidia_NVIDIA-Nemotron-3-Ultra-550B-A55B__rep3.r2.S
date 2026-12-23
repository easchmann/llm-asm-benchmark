.text
.globl trmm
.type trmm, @function
.align 16
trmm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64):
    # rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [alpha, alpha, alpha, alpha]
    movq    %rcx, %r14          # r14 = A (base)
    movq    %r8,  %r15          # r15 = B (base)

    # Compute strides and chunk count
    movq    %r12, %r9
    shlq    $3, %r9             # r9 = m * 8 (stride A in bytes)
    movq    %r13, %r10
    shlq    $3, %r10            # r10 = n * 8 (stride B in bytes)
    movq    %r13, %r11
    shrq    $2, %r11            # r11 = n / 4 (number of 4-column chunks)

    # Initialize base pointers for i=0
    movq    %r15, %r8           # r8 = B + i * stride_B (starts at row 0)
    movq    %r14, %rdx          # rdx = A + i * 8 (starts at column 0)
    xorq    %rbx, %rbx          # rbx = i = 0

.outer_loop:
    # Column chunk offset (bytes)
    xorq    %rbp, %rbp
    # Chunk counter
    movq    %r11, %rsi
    testq   %rsi, %rsi
    jz      .remainder_loop

.vector_loop:
    # Load accumulator: B[i, j:j+3]
    vmovupd (%r8,%rbp), %ymm1

    # Inner loop over k = i+1 .. m-1 (while loop with pre-check)
    leaq    1(%rbx), %rax       # rax = i+1
    imulq   %r9, %rax           # rax = (i+1) * stride_A
    addq    %rdx, %rax          # rax = &A[(i+1)*m + i] (first k)
    leaq    (%r8,%r10), %rdi    # rdi = &B[(i+1)*n + 0] (first k row)
    leaq    1(%rbx), %rcx       # rcx = k = i+1
    jmp     .inner_loop_check

.inner_loop:
    vbroadcastsd (%rax), %ymm2          # ymm2 = A[k,i] broadcast
    vmovupd      (%rdi,%rbp), %ymm3     # ymm3 = B[k, j:j+3]
    vfmadd231pd  %ymm2, %ymm3, %ymm1    # ymm1 += ymm2 * ymm3
    addq         %r9, %rax              # next A[k,i]
    addq         %r10, %rdi             # next row of B
    incq         %rcx
.inner_loop_check:
    cmpq         %r12, %rcx
    jl           .inner_loop

    # Scale by alpha and store
    vmulpd       %ymm0, %ymm1, %ymm1
    vmovupd      %ymm1, (%r8,%rbp)

    # Next chunk of 4 columns
    addq         $32, %rbp
    decq         %rsi
    jnz          .vector_loop

.remainder_loop:
    # Process remaining n % 4 columns (1 at a time)
    movq    %r13, %rcx
    andq    $3, %rcx                # rcx = n % 4
    testq   %rcx, %rcx
    jz      .outer_next

.remainder_column_loop:
    vmovsd (%r8,%rbp), %xmm1        # Load B[i, j]

    # Inner loop over k (scalar, while loop with pre-check)
    leaq    1(%rbx), %rax
    imulq   %r9, %rax
    addq    %rdx, %rax              # rax = &A[(i+1)*m + i]
    leaq    (%r8,%r10), %rdi        # rdi = &B[(i+1)*n + 0]
    leaq    1(%rbx), %rsi           # rsi = k = i+1
    jmp     .inner_scalar_check

.inner_scalar_loop:
    vmovsd        (%rax), %xmm2                 # xmm2 = A[k,i]
    vfmadd231sd   (%rdi,%rbp), %xmm2, %xmm1     # xmm1 += xmm2 * B[k,j]
    addq          %r9, %rax
    addq          %r10, %rdi
    incq          %rsi
.inner_scalar_check:
    cmpq          %r12, %rsi
    jl            .inner_scalar_loop

    vmulsd  %xmm0, %xmm1, %xmm1                 # Scale by alpha
    vmovsd  %xmm1, (%r8,%rbp)                   # Store B[i,j]

    addq    $8, %rbp
    decq    %rcx
    jnz     .remainder_column_loop

.outer_next:
    incq    %rbx                # i++
    addq    $8, %rdx            # next column of A
    addq    %r10, %r8           # next row of B
    cmpq    %r12, %rbx
    jl      .outer_loop

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
