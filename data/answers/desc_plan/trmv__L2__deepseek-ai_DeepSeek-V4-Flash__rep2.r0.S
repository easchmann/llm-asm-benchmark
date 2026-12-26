.globl trmv

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Special case: n == 1
    cmpq $1, %rdi
    jne .Lgeneral_case
    # y[0] = L[0][0]*x[0]
    movsd (%rsi), %xmm0
    mulsd (%rdx), %xmm0
    movsd %xmm0, (%rcx)
    jmp .Ldone

.Lgeneral_case:
    # Save n in r14
    movq %rdi, %r14
    # i = 0
    xorq %r12, %r12          # r12 = i

.Louter_loop:
    # Check if i >= n
    cmpq %r14, %r12
    jge .Ldone

    # row pointer = L + i*n*8
    movq %r12, %r11          # r11 = i
    imulq %r14, %r11         # r11 = i*n
    shlq $3, %r11            # r11 = i*n*8
    leaq (%rsi,%r11), %r8    # r8 = &L[i][0]

    # Initialize accumulator xmm0 = 0.0
    xorpd %xmm0, %xmm0

    # k = i+1 (number of elements in this row)
    leaq 1(%r12), %r13       # r13 = j_max = i+1
    # r9 = current j = 0
    xorq %r9, %r9

    # Vector loop: process 4 doubles at a time while (j+3 < i+1)
    movq %r13, %r10          # r10 = remaining count = i+1
    shrq $2, %r10            # number of 4-element chunks
    je .Lscalar_tail

    # Set up 256-bit zero vector
    vxorpd %ymm1, %ymm1, %ymm1

.Lvec_loop:
    # Load 4 elements of L row: L[i][j..j+3]
    vmovupd (%r8,%r9,8), %ymm2
    # Load 4 elements of x: x[j..j+3]
    vmovupd (%rdx,%r9,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $4, %r9
    decq %r10
    jne .Lvec_loop

    # Horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm0

    # Check tail: remaining elements = (i+1) % 4
    movq %r13, %r10
    andq $3, %r10
    jmp .Lprocess_tail

.Lscalar_tail:
    movq %r13, %r10          # remaining = i+1

.Lprocess_tail:
    # Tail of 2 elements
    cmpq $2, %r10
    jl .Ltail1
    # Use SSE2 for 2 doubles
    movupd (%r8,%r9,8), %xmm2
    movupd (%rdx,%r9,8), %xmm3
    mulpd %xmm3, %xmm2
    addpd %xmm2, %xmm0
    addq $2, %r9
    subq $2, %r10

.Ltail1:
    # Tail of 1 element
    cmpq $1, %r10
    jl .Lstore_y
    movsd (%r8,%r9,8), %xmm2
    mulsd (%rdx,%r9,8), %xmm2
    addsd %xmm2, %xmm0

.Lstore_y:
    # Store y[i] = sum
    movq %r12, %r11
    shlq $3, %r11            # r11 = i*8
    movsd %xmm0, (%rcx,%r11)

    # Increment i
    incq %r12
    jmp .Louter_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
