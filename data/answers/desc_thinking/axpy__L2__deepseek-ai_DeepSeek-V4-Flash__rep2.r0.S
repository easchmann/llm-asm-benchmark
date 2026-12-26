# axpy: y = a * x + y
# void axpy(long n, double a, const double *x, double *y)
# System V AMD64: rdi=n, xmm0=a, rsi=x, rdx=y
# SSE2+ (AVX/AVX2 allowed), no AVX-512
    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Check for small n (handle scalar or 2-element)
    cmp $4, %rdi
    jl  .Lsmall

    # Use AVX for 4-element chunks (32 bytes)
    # Load scalar into all lanes of ymm8
    vbroadcastsd %xmm0, %ymm8

    # Process 4 elements per iteration (vector width 4 doubles)
    movq %rdi, %rax          # copy n
    andq $-4, %rax           # n4 = n & ~3 (multiple of 4)
    xorl %ecx, %ecx          # i = 0

.Lloop4:
    # Check if we have at least 4 elements left? (while loop)
    cmpq %rcx, %rax
    je  .Ldone4

    vmovupd (%rsi,%rcx,8), %ymm0   # load x[i:i+3]
    vmovupd (%rdx,%rcx,8), %ymm1   # load y[i:i+3]
    vfmadd231pd %ymm8, %ymm0, %ymm1 # ymm1 = a*x + y (fused multiply-add)
    vmovupd %ymm1, (%rdx,%rcx,8)   # store back

    addq $4, %rcx
    jmp .Lloop4

.Ldone4:
    # Handle remainder (0..3 elements)
    movq %rdi, %rax
    andq $3, %rax           # rem = n % 4
    jz  .Ldone

    # Vector of 2 for remainder (if >=2)
    cmpq $2, %rax
    jl  .Lone

    # Process 2 elements (16 bytes)
    vmovupd (%rsi,%rcx,8), %xmm2   # load x[i:i+1]
    vmovupd (%rdx,%rcx,8), %xmm3   # load y[i:i+1]
    vfmadd231pd %xmm0, %xmm2, %xmm3 # xmm3 = a*x + y
    vmovupd %xmm3, (%rdx,%rcx,8)
    addq $2, %rcx
    subq $2, %rax

.Lone:
    # Process 1 element (if remainder)
    cmpq $0, %rax
    je  .Ldone
    movsd (%rsi,%rcx,8), %xmm4    # load x[i]
    movsd (%rdx,%rcx,8), %xmm5    # load y[i]
    mulsd %xmm0, %xmm4            # a*x
    addsd %xmm5, %xmm4            # a*x + y
    movsd %xmm4, (%rdx,%rcx,8)    # store

.Ldone:
    ret

# Small n path (1,2,3 elements) – simple scalar loop
.Lsmall:
    xorl %ecx, %ecx
.Lsmall_loop:
    cmpq %rcx, %rdi
    je  .Ldone
    movsd (%rsi,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdx,%rcx,8)
    incq %rcx
    jmp .Lsmall_loop

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
