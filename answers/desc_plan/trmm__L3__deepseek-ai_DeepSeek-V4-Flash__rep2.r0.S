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
    movq %rdi, %rbx          # m (saved)
    movq %rsi, %r12          # n (saved)
    movsd %xmm0, %xmm1       # alpha copy (for scalar)

    # Compute strides
    movq %rbx, %r13          # r13 = m
    shlq $3, %r13            # m * 8 (A row stride bytes)
    movq %r12, %r14          # r14 = n
    shlq $3, %r14            # n * 8 (B row stride bytes)

    # Prepare alpha broadcast for AVX (in ymm0)
    vbroadcastsd %xmm0, %ymm0   # ymm0 = {alpha, alpha, alpha, alpha}

    # Outer loop: i = m-1 down to 0
    leaq -1(%rbx), %r8       # i = m-1
.Louter_loop:
    cmp $0, %r8
    jl .Ldone

    # Compute B_basis for row i: B + i*n*8
    movq %r14, %rax          # n*8
    imulq %r8, %rax
    addq %rcx, %rax          # base_ptr = B + i*n*8

    # Compute A_basis for row i: A + i*8 (within row)
    leaq (%rdx,%r8,8), %r10  # A_base = A + i*8

    # Middle loop over j: vector 4 at a time
    xorl %r9d, %r9d          # j = 0
.Lvector_loop:
    leaq 4(%r9), %r11
    cmpq %r12, %r11
    jg .Lscalar_loop

    # Initialize accumulator = B[i][j..j+3]
    movq %rax, %rdi          # row base
    vmovupd (%rdi,%r9,8), %ymm2   # ymm2 = B[i][j..j+3]

    # k = i+1
    leaq 1(%r8), %r15        # k_start = i+1
    leaq (%rdx,%r15,8), %r11 # A_ptr = A + k_start*m*8? No, wrong: we need A + k*(m*8) + i*8.
    # Actually for A[k][i]: address = A + k*(m*8) + i*8
    # For k_start = i+1:
    movq %r13, %rax          # m*8
    imulq %r15, %rax
    addq %r10, %rax          # A_ptr = A + (i+1)*m*8 + i*8   (since r10 = A + i*8)

    # B_ptr = B + (i+1)*n*8 + j*8
    movq %r14, %rdi          # n*8
    imulq %r15, %rdi
    addq %rcx, %rdi
    leaq (%rdi,%r9,8), %rdi  # B_ptr = B + (i+1)*n*8 + j*8

    # inner k loop
    cmpq %rbx, %r15          # k_start < m? (if k_start == m, skip)
    jae .Linner_done

.Linner_loop:
    # Load A[k][i] and broadcast
    vbroadcastsd (%rax), %ymm3   # ymm3 = A[k][i]
    vmovupd (%rdi), %ymm4        # ymm4 = B[k][j..j+3]
    vfmadd231pd %ymm3, %ymm4, %ymm2   # acc += A[k][i] * B[k][j]

    # Advance pointers
    addq %r13, %rax          # A_ptr += m*8
    addq %r14, %rdi          # B_ptr += n*8
    incq %r15                # k++
    cmpq %rbx, %r15
    jl .Linner_loop

.Linner_done:
    # Multiply accumulator by alpha
    vmulpd %ymm0, %ymm2, %ymm2
    # Store back to B[i][j..j+3]
    movq %rcx, %rdi
    addq %r14, %rdi
    imulq %r8, %rdi
    addq %rdi, %rcx? # Don't modify rcx! Use another register.
    # Recompute row base: B + i*n*8
    movq %r14, %rdi
    imulq %r8, %rdi
    addq %rcx, %rdi
    vmovupd %ymm2, (%rdi,%r9,8)

    addq $4, %r9
    jmp .Lvector_loop

.Lscalar_loop:
    cmp %r12, %r9
    jge .Lnext_i

    # scalar processing for column j
    movq %r14, %rax
    imulq %r8, %rax
    addq %rcx, %rax          # base row i
    movsd (%rax,%r9,8), %xmm2   # acc = B[i][j]

    # k = i+1
    leaq 1(%r8), %r15
    # A_ptr = A + (i+1)*m*8 + i*8
    movq %r13, %rax
    imulq %r15, %rax
    addq %r10, %rax
    # B_ptr = B + (i+1)*n*8 + j*8
    movq %r14, %rdi
    imulq %r15, %rdi
    addq %rcx, %rdi
    leaq (%rdi,%r9,8), %rdi

    cmpq %rbx, %r15
    jae .Lscalar_done

.Lscalar_inner:
    movsd (%rax), %xmm3
    movsd (%rdi), %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    addq %r13, %rax
    addq %r14, %rdi
    incq %r15
    cmpq %rbx, %r15
    jl .Lscalar_inner

.Lscalar_done:
    mulsd %xmm1, %xmm2
    # store to B[i][j]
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
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size trmm, .-trmm
