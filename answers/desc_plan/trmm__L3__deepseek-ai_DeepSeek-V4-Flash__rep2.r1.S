.globl trmm
.type trmm, @function

.section .text
trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    movq %rdi, %rbx          # m
    movq %rsi, %r12          # n
    movsd %xmm0, %xmm1       # alpha copy (for scalar)

    # Compute strides (bytes)
    movq %rbx, %r13
    shlq $3, %r13            # r13 = m * 8 (A row stride)
    movq %r12, %r14
    shlq $3, %r14            # r14 = n * 8 (B row stride)

    # Prepare alpha broadcast for AVX
    vbroadcastsd %xmm0, %ymm0   # ymm0 = {alpha, alpha, alpha, alpha}

    # Outer loop: i = m-1 down to 0
    leaq -1(%rbx), %r8       # i = m-1
.Louter_loop:
    cmp $0, %r8
    jl .Ldone

    # Middle loop: vectorized over 4 columns at a time
    xorl %r9d, %r9d          # j = 0
.Lvector_loop:
    leaq 4(%r9), %r11
    cmpq %r12, %r11
    jg .Lscalar_loop         # if j+4 > n, go to scalar

    # Initialize accumulator: load B[i][j..j+3]
    movq %r14, %rax
    imulq %r8, %rax
    addq %rcx, %rax          # rax = B + i*n*8
    vmovupd (%rax,%r9,8), %ymm2   # ymm2 = B[i][j..j+3]

    # k = i+1
    leaq 1(%r8), %r15        # k = i+1
    # A_ptr = A + k*m*8 + i*8
    movq %r13, %rax
    imulq %r15, %rax
    leaq (%rdx,%rax), %r10   # r10 = A + k*m*8
    addq %r8, %r10
    shlq $3, %r10            # r10 = A + k*m*8 + i*8

    # B_ptr = B + k*n*8 + j*8
    movq %r14, %rdi
    imulq %r15, %rdi
    addq %rcx, %rdi
    leaq (%rdi,%r9,8), %rdi  # rdi = B + k*n*8 + j*8

    # Inner k loop
    cmpq %rbx, %r15          # if k >= m, skip
    jae .Linner_done

.Linner_loop:
    vbroadcastsd (%r10), %ymm3    # ymm3 = A[k][i] broadcast
    vmovupd (%rdi), %ymm4         # ymm4 = B[k][j..j+3]
    vfmadd231pd %ymm3, %ymm4, %ymm2   # acc += A[k][i] * B[k][j]

    # Advance pointers by row strides
    addq %r13, %r10          # A_ptr += m*8
    addq %r14, %rdi          # B_ptr += n*8
    incq %r15                # k++
    cmpq %rbx, %r15
    jl .Linner_loop

.Linner_done:
    # Multiply accumulator by alpha and store back
    vmulpd %ymm0, %ymm2, %ymm2
    movq %r14, %rax
    imulq %r8, %rax
    addq %rcx, %rax
    vmovupd %ymm2, (%rax,%r9,8)

    addq $4, %r9
    jmp .Lvector_loop

    # Scalar remainder for columns not covered by vector loop
.Lscalar_loop:
    cmpq %r12, %r9
    jge .Lnext_i

    # Initialize scalar accumulator: B[i][j]
    movq %r14, %rax
    imulq %r8, %rax
    addq %rcx, %rax
    movsd (%rax,%r9,8), %xmm2   # acc = B[i][j]

    # k = i+1
    leaq 1(%r8), %r15
    # A_ptr = A + k*m*8 + i*8
    movq %r13, %rax
    imulq %r15, %rax
    leaq (%rdx,%rax), %r10
    addq %r8, %r10
    shlq $3, %r10

    # B_ptr = B + k*n*8 + j*8
    movq %r14, %rdi
    imulq %r15, %rdi
    addq %rcx, %rdi
    leaq (%rdi,%r9,8), %rdi

    cmpq %rbx, %r15
    jae .Lscalar_done

.Lscalar_inner:
    movsd (%r10), %xmm3
    movsd (%rdi), %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    addq %r13, %r10
    addq %r14, %rdi
    incq %r15
    cmpq %rbx, %r15
    jl .Lscalar_inner

.Lscalar_done:
    mulsd %xmm1, %xmm2
    movq %r14, %rax
    imulq %r8, %rax
    addq %rcx, %rax
    movsd %xmm2, (%rax,%r9,8)

    incq %r9
    jmp .Lscalar_loop

.Lnext_i:
    decq %r8
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size trmm, .-trmm
