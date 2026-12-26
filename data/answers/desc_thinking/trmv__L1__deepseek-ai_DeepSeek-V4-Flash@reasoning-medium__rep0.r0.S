.text
.globl trmv
.type trmv, @function
trmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx            # rbx = n
    xorq %r12, %r12            # r12 = i = 0

.Lrow_loop:
    cmpq %rbx, %r12            # if i >= n, done
    jge .Ldone

    # compute row_base = L + i*n
    movq %r12, %rax
    imulq %rbx, %rax           # rax = i*n
    leaq (%rsi,%rax,8), %r13   # r13 = L + i*n*8 (row pointer)

    # length of row i = i+1
    leaq 1(%r12), %r14         # r14 = i+1

    # initialize accumulator to 0
    vxorpd %ymm0, %ymm0, %ymm0

    # vector loop: process multiples of 4
    movq %r14, %rax
    andq $-4, %rax             # rax = vector_count (floor(length/4)*4)
    je .Ltail

    xorq %r9, %r9
.Lvector_loop:
    vmovupd (%r13,%r9,8), %ymm1   # load 4 L values
    vmovupd (%rdx,%r9,8), %ymm2   # load 4 x values
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %r9
    cmpq %rax, %r9
    jl .Lvector_loop

    # horizontal sum of ymm0 into low double of xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

.Ltail:
    movq %r14, %rax
    andq $3, %rax              # remainder = length % 4
    je .Lstore

    # start index for tail = vector_count
    movq %r14, %r9
    andq $-4, %r9
    xorq %r10, %r10            # tail counter
.Ltail_loop:
    vmovsd (%r13,%r9,8), %xmm1
    vmovsd (%rdx,%r9,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r9
    incq %r10
    cmpq %rax, %r10
    jl .Ltail_loop

.Lstore:
    vmovsd %xmm0, (%rcx,%r12,8)  # y[i] = sum
    incq %r12
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size trmv, .-trmv
