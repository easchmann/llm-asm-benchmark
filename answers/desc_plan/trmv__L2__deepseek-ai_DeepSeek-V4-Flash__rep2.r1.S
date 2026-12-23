.globl trmv

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    cmpq $1, %rdi
    jne .Lgeneral_case
    movsd (%rsi), %xmm0
    mulsd (%rdx), %xmm0
    movsd %xmm0, (%rcx)
    jmp .Ldone

.Lgeneral_case:
    movq %rdi, %r14          # r14 = n
    xorq %r12, %r12          # r12 = i

.Louter_loop:
    cmpq %r14, %r12
    jge .Ldone

    # row pointer = L + i*n*8
    movq %r12, %r11
    imulq %r14, %r11
    shlq $3, %r11
    leaq (%rsi,%r11), %r8    # r8 = &L[i][0]

    # k = i+1 (number of elements)
    leaq 1(%r12), %r13       # r13 = i+1

    # Accumulator: use a scalar in xmm0, but for vector we use ymm1 accumulator
    # Initialize vector accumulator
    vxorpd %ymm1, %ymm1, %ymm1

    # r9 = j = 0
    xorq %r9, %r9
    # r10 = number of 4-element chunks
    movq %r13, %r10
    shrq $2, %r10
    testq %r10, %r10
    je .Lskip_vec

    # Vector loop
.Lvec_loop:
    vmovupd (%r8,%r9,8), %ymm2
    vmovupd (%rdx,%r9,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $4, %r9
    decq %r10
    jne .Lvec_loop

.Lskip_vec:
    # Horizontal sum of ymm1 into xmm4 (scalar accumulator)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1   # xmm1 = [a0+a2, a1+a3]
    vpermilpd $1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm4   # xmm4 = scalar sum

    # Tail handling
    movq %r13, %r10
    andq $3, %r10                # remaining = (i+1) % 4

    # 2-element tail
    cmpq $2, %r10
    jl .Ltail1_check
    # Use scalar accumulation for the 2 tail elements
    movsd (%r8,%r9,8), %xmm2
    mulsd (%rdx,%r9,8), %xmm2
    addsd %xmm2, %xmm4
    movsd 8(%r8,%r9,8), %xmm2
    mulsd 8(%rdx,%r9,8), %xmm2
    addsd %xmm2, %xmm4
    addq $2, %r9
    subq $2, %r10

.Ltail1_check:
    cmpq $1, %r10
    jl .Lstore_y
    movsd (%r8,%r9,8), %xmm2
    mulsd (%rdx,%r9,8), %xmm2
    addsd %xmm2, %xmm4

.Lstore_y:
    movq %r12, %r11
    shlq $3, %r11
    movsd %xmm4, (%rcx,%r11)

    incq %r12
    jmp .Louter_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
