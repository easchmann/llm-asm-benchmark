    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r15        # n
    movq %rsi, %r12        # L base
    movq %rdx, %r13        # x base
    movq %rcx, %r14        # y base

    # Loop over rows i = 0 .. n-1
    xorq %rbx, %rbx        # i = 0

.Lrow_loop:
    cmpq %r15, %rbx
    jge .Ldone

    # Compute row offset: i * n
    movq %rbx, %rax
    imulq %r15, %rax
    leaq (%r12,%rax,8), %r8   # r8 = &L[i][0]

    # Initialize sum to 0.0
    vxorpd %ymm1, %ymm1, %ymm1   # vector accumulator for 4 doubles
    vxorpd %xmm0, %xmm0, %xmm0   # scalar accumulator for remainder

    # j = 0
    xorq %r9, %r9           # j = 0

    # row_len = i + 1
    leaq 1(%rbx), %rax

    # If row_len >= 4, do vector part
    cmpq $4, %rax
    jl  .Lscalar_loop

    # Number of 4-element chunks: row_len / 4
    movq %rax, %rcx
    shrq $2, %rcx           # rcx = number of 4-element chunks

    # Vector loop: process 4 columns at a time
    xorq %r10, %r10         # chunk index = 0
.Lvec_loop:
    cmpq %rcx, %r10
    jge .Lvec_done

    # Load 4 L values: L[i][j..j+3]
    vmovupd (%r8,%r10,8), %ymm2
    # Load 4 x values: x[j..j+3]
    vmovupd (%r13,%r10,8), %ymm3
    # Multiply and accumulate
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1

    addq $4, %r10
    jmp .Lvec_loop

.Lvec_done:
    # Reduce ymm1 into xmm0 (lower 64 bits)
    vextractf128 $1, %ymm1, %xmm2   # high 2 doubles -> xmm2
    vaddpd %xmm2, %xmm1, %xmm1      # xmm1 = low2 + high2
    vpermilpd $1, %xmm1, %xmm2      # xmm2 = [xmm1[1], xmm1[1]] 
    vaddsd %xmm2, %xmm1, %xmm0      # xmm0 = low + high

    # Now j = number of 4-element chunks * 4
    shlq $2, %rcx
    movq %rcx, %r9          # j = processed count

.Lscalar_loop:
    # scalar loop for remaining elements: j < i+1
    leaq 1(%rbx), %rax      # row_len = i+1
    cmpq %rax, %r9
    jge .Lrow_done

    # sum += L[i][j] * x[j]
    movsd (%r8,%r9,8), %xmm2
    mulsd (%r13,%r9,8), %xmm2
    addsd %xmm2, %xmm0

    incq %r9
    jmp .Lscalar_loop

.Lrow_done:
    # store result y[i] = sum
    movsd %xmm0, (%r14,%rbx,8)

    incq %rbx
    jmp .Lrow_loop

.Ldone:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size trmv, .-trmv
