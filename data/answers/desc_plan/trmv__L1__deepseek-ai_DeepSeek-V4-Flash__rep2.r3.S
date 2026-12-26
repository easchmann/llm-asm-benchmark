    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13

    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y

    # r12 = n * 8   (byte stride per row)
    movq %rdi, %r12
    shlq $3, %r12

    # r13 = L base
    movq %rsi, %r13

    # Outer loop over rows i = 0..n-1
    xorl %ebx, %ebx            # i = 0

.Lrow_loop:
    cmpq %rdi, %rbx
    jge .Ldone

    # r8 = row_base = L + i*n*8
    movq %rbx, %rax
    imulq %r12, %rax
    addq %r13, %rax
    movq %rax, %r8

    # r9 = x (pointer to start of x)
    movq %rdx, %r9

    # rbp = number of elements in this row = i+1
    leaq 1(%rbx), %rbp

    # Clear accumulator (ymm0 = 0) for vector portion
    vxorpd %ymm0, %ymm0, %ymm0

    # If row length < 4, go directly to scalar tail
    cmpq $4, %rbp
    jl .Lscalar_tail_init

    # Vector loop: process 4 doubles at a time
    xorl %r10d, %r10d         # j = 0
.Lvector_loop:
    leaq 4(%r10), %r11        # j+4
    cmpq %rbp, %r11
    jg .Lvector_done

    # Load 4 doubles from L (row_base + j*8)
    vmovupd (%r8), %ymm1
    # Load 4 doubles from x (x + j*8)
    vmovupd (%r9), %ymm2
    # Multiply and accumulate
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    # Advance pointers by 32 bytes
    addq $32, %r8
    addq $32, %r9
    addq $4, %r10
    jmp .Lvector_loop

.Lvector_done:
    # Horizontal sum of ymm0: sum all 4 lanes into scalar
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Now xmm0 contains the scalar sum of the vector portion

    # Continue with scalar tail starting at j = r10
    jmp .Lscalar_tail

.Lscalar_tail_init:
    xorl %r10d, %r10d         # j = 0
    vxorpd %xmm0, %xmm0, %xmm0  # scalar accumulator = 0

.Lscalar_tail:
    # Scalar tail: process remaining elements
    cmpq %rbp, %r10
    jge .Lstore_result

.Lscalar_loop:
    # acc += L[row_base + j*8] * x[j*8]
    movsd (%r8), %xmm1        # double from L
    movsd (%r9), %xmm2        # double from x
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0        # scalar accumulate (not vector)
    addq $8, %r8
    addq $8, %r9
    addq $1, %r10
    cmpq %rbp, %r10
    jl .Lscalar_loop

.Lstore_result:
    # Store result to y[i] = y + i*8
    movq %rbx, %rax
    shlq $3, %rax
    addq %rcx, %rax
    movsd %xmm0, (%rax)       # store scalar double

    # Increment row index
    incq %rbx
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size trmv, .-trmv
