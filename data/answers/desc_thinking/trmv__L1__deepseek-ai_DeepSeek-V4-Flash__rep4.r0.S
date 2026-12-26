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

    # Save registers we use for arguments
    movq %rdi, %r15        # n
    movq %rsi, %r12        # L base
    movq %rdx, %r13        # x base
    movq %rcx, %r14        # y base

    # Loop over rows i = 0 .. n-1
    xorq %rbx, %rbx        # i = 0

.Lrow_loop:
    cmpq %r15, %rbx
    jge .Ldone

    # For each row i, we compute sum = Σ_{j=0..i} L[i][j] * x[j]
    # L[i][j] is at L + i*n + j
    # We'll process up to 4 columns at a time if possible (AVX2).

    # rcx = i * n  (row offset)
    movq %rbx, %rax
    imulq %r15, %rax
    leaq (%r12,%rax,8), %r8   # r8 = &L[i][0]

    # r9 = row pointer for L, r10 = x pointer
    # We'll manually unroll for 4 elements and do remainder.

    xorps %xmm0, %xmm0      # sum = 0.0 (low part)
    vxorpd %ymm1, %ymm1, %ymm1   # sum for vector part (4 doubles)

    # j = 0
    xorq %r9, %r9           # j = 0

    # If row length (i+1) >= 4, do vector part
    leaq 1(%rbx), %rax      # row_len = i+1
    cmpq $4, %rax
    jl  .Lscalar_loop

    # Vector loop: process 4 doubles at a time
    movq %rbx, %rcx
    addq $1, %rcx           # row_len
    shrq $2, %rcx           # number of 4-element chunks
    xorq %r10, %r10         # j = 0

.Lvec_loop:
    cmpq %rcx, %r10
    jge .Lvec_done

    # Load 4 L values: L[i][j..j+3]
    vmovupd (%r8,%r10,8), %ymm0
    # Load 4 x values: x[j..j+3]
    vmovupd (%r13,%r10,8), %ymm2
    vmulpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm0, %ymm1, %ymm1

    addq $4, %r10
    jmp .Lvec_loop

.Lvec_done:
    # Reduce ymm1 into one double in xmm0 (lower 64 bits)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm0

    # Now j = number of 4-element chunks * 4
    shlq $2, %rcx
    movq %rcx, %r9          # j = processed count

.Lscalar_loop:
    # scalar loop for remaining elements: j < i+1
    leaq 1(%rbx), %rax      # row_len = i+1
    cmpq %rax, %r9
    jge .Lrow_done

    # sum += L[i][j] * x[j]
    movsd (%r8,%r9,8), %xmm1
    mulsd (%r13,%r9,8), %xmm1
    addsd %xmm1, %xmm0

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
