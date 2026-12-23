.globl trmv
.type trmv, @function

trmv:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved regs
    movq %rdi, %r12          # n
    movq %rsi, %r13          # L
    movq %rdx, %r14          # x
    movq %rcx, %r15          # y

    xorl %ebp, %ebp          # i = 0
    movq %r13, %rax          # row_ptr = L (for i=0)

    # Outer loop over rows
.Louter:
    cmpq %r12, %rbp
    jge .Ldone

    # Zero accumulators: ymm0 for vector part, xmm3 for scalar part
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm3, %xmm3, %xmm3

    # Prepare pointers
    movq %rax, %rbx          # load_ptr = row_ptr
    movq %r14, %rcx          # x_ptr = x base
    movq %rbp, %rdi          # j = i (temporary)

    # Compute number of vector iterations = (i+1)/4
    leaq 1(%rbp), %rdx       # i+1
    shrq $2, %rdx            # /4
    testq %rdx, %rdx
    je .Lscalar_loop

    # Vector loop: 4 doubles at a time
.Lvector_loop:
    vmovupd (%rbx), %ymm1
    vmovupd (%rcx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $32, %rbx
    addq $32, %rcx

    decq %rdx
    jne .Lvector_loop

    # Scalar remainder loop: j from vector_end to i
.Lscalar_loop:
    # Current j value: compute j = (original (i+1)/4)*4 + (i - (i+1)/4*4)
    # Simpler: we can recompute j from pointers - but keep it explicit:
    leaq 1(%rbp), %rsi       # i+1
    andq $-4, %rsi           # vector_end = ((i+1)&~3)
    cmpq %rsi, %rbp
    jl .Lreduce              # if i < vector_end, no remainder

.Lscalar_iter:
    vmovsd (%rbx), %xmm1
    vmovsd (%rcx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3

    addq $8, %rbx
    addq $8, %rcx
    incq %rsi                # j++
    cmpq %rbp, %rsi
    jle .Lscalar_iter

.Lreduce:
    # Reduce ymm0 to a single scalar, add scalar remainder
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0

    # Store result to y[i]
    movq %r15, %rdi
    shlq $3, %rbp
    addq %rbp, %rdi
    shrq $3, %rbp
    vmovsd %xmm0, (%rdi)

    # Prepare next row: add n*8 to row_ptr
    movq %r12, %rsi
    shlq $3, %rsi            # n*8
    addq %rsi, %rax

    incq %rbp
    jmp .Louter

.Ldone:
    # Restore callee-saved regs
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size trmv, .-trmv
