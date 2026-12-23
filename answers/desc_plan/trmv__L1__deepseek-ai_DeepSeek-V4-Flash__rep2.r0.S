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

    # r13 = L base (we keep it fixed)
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

    # Clear accumulator (ymm0 = 0)
    vxorpd %ymm0, %ymm0, %ymm0

    # If row length < 4, go to scalar tail
    cmpq $4, %rbp
    jl .Lscalar_tail

    # Vector loop: process 4 doubles at a time
    xorl %r10d, %r10d         # j = 0
.Lvector_loop:
    cmpq %rbp, %r10d
    jge .Lscalar_tail
    leaq 4(%r10), %r11        # j+4
    cmpq %rbp, %r11
    jg .Lscalar_tail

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
    addl $4, %r10d
    jmp .Lvector_loop

.Lscalar_tail:
    # Scalar tail: process remaining elements (0..3)
    cmpq %rbp, %r10d
    jge .Lstore_result

.Lscalar_loop:
    # acc += L[row_base + j*8] * x[j*8]
    movsd (%r8), %xmm1        # double from L
    movsd (%r9), %xmm2        # double from x
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r8
    addq $8, %r9
    incl %r10d
    cmpq %rbp, %r10d
    jl .Lscalar_loop

.Lstore_result:
    # Store result to y[i] = y + i*8
    movq %rbx, %rax
    shlq $3, %rax
    addq %rcx, %rax
    vmovsd %xmm0, (%rax)

    # Increment row index
    incl %ebx
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size trmv, .-trmv
