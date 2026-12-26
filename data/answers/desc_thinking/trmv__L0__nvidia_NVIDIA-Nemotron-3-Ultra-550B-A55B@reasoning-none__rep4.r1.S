.text
.globl trmv
.type trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
trmv:
    # RDI = n, RSI = L, RDX = x, RCX = y
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    testq %rdi, %rdi
    jle .Lexit

    movq %rdi, %rbx          # n
    movq %rsi, %r12          # L
    movq %rdx, %r13          # x
    movq %rcx, %r14          # y
    xorl %r15d, %r15d        # i = 0

.Louter_loop:
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    xorl %eax, %eax              # j = 0

    movq %r15, %rdi
    imulq %rbx, %rdi             # rdi = i * n
    leaq (%r12,%rdi,8), %rdi     # rdi = &L[i*n]
    movq %r13, %rsi              # rsi = x

    # Vectorized inner loop: process 4 elements per iteration
    movq %r15, %rdx
    shrq $2, %rdx                # rdx = (i+1) / 4 (iteration count)
    testq %rdx, %rdx
    jz .Lscalar_loop

.Lvector_loop:
    vmovupd (%rdi,%rax,8), %ymm1     # load 4 L elements
    vmovupd (%rsi,%rax,8), %ymm2     # load 4 x elements
    vmulpd %ymm2, %ymm1, %ymm1       # multiply
    vaddpd %ymm1, %ymm0, %ymm0       # accumulate
    addq $4, %rax
    decq %rdx
    jnz .Lvector_loop

.Lscalar_loop:
    cmpq %r15, %rax
    jg .Lstore_result

.Lscalar_loop_body:
    vmovsd (%rdi,%rax,8), %xmm1      # load L[i*n+j]
    vmovsd (%rsi,%rax,8), %xmm2      # load x[j]
    vmulsd %xmm2, %xmm1, %xmm1       # multiply
    vaddsd %xmm1, %xmm0, %xmm0       # accumulate
    incq %rax
    cmpq %r15, %rax
    jle .Lscalar_loop_body

.Lstore_result:
    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1    # high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0       # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0      # horizontal add
    vmovsd %xmm0, (%r14,%r15,8)      # store y[i]

    incq %r15
    cmpq %rbx, %r15
    jl .Louter_loop

.Lexit:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size trmv, .-trmv
