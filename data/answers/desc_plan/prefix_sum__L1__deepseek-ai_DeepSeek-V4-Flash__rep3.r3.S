    .text
    .globl prefix_sum

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    movq %rdi, %r10       # Save n in r10
    xorl %ebx, %ebx       # rbx = 0 (scalar prefix sum)

    # Compute vec_count = n / 4 and rem = n % 4
    movq %r10, %rax
    shrq $2, %rax         # rax = n/4 (vec_count)
    movq %r10, %rcx
    andq $3, %rcx         # rcx = n%4 (rem)

    testq %rax, %rax
    jz .Lscalar_loop      # If no vectors, go to scalar

    # Vector loop: process groups of 4 longs with AVX2
    movq %rax, %r11       # save vec_count in r11
    movq %rsi, %r12       # r12 = current a pointer
    movq %rdx, %r13       # r13 = current out pointer
    xorl %r8d, %r8d       # r8 = vector index

.Lvector_loop:
    # Load 4 longs from a (each element is 8 bytes, 4 elements = 32 bytes)
    vmovdqu (%r12), %ymm1   # load 32 bytes

    # Compute prefix within this vector (4 lanes)
    vmovdqa %ymm1, %ymm2
    vpslldq $8, %ymm2, %ymm3   # ymm3 = [0, a[0], a[1], a[2]]
    vpaddq %ymm3, %ymm1, %ymm1 # ymm1 = [a[0], a[0]+a[1], a[1]+a[2], a[2]+a[3]]

    vpslldq $16, %ymm1, %ymm3  # ymm3 = [0, 0, a[0], a[0]+a[1]]
    vpaddq %ymm3, %ymm1, %ymm1 # ymm1 = [a[0], a[0]+a[1], a[0]+a[1]+a[2], a[0]+a[1]+a[2]+a[3]]

    # Add scalar base (rbx) to all lanes
    vmovq %rbx, %xmm4
    vpbroadcastq %xmm4, %ymm4
    vpaddq %ymm4, %ymm1, %ymm1 # Add base to prefix

    # Store result to out
    vmovdqu %ymm1, (%r13)

    # Update scalar base: sum of the 4 elements in this vector
    movq (%r12), %rax
    addq 8(%r12), %rax
    addq 16(%r12), %rax
    addq 24(%r12), %rax
    addq %rax, %rbx

    # Advance pointers by 32 bytes (4 longs)
    addq $32, %r12
    addq $32, %r13

    incq %r8
    cmpq %r11, %r8
    jl .Lvector_loop

.Lscalar_loop:
    testq %rcx, %rcx
    jz .Ldone

    # Scalar remainder loop: process remaining rem elements (1-3)
    xorl %r9d, %r9d
.Lscalar_iter:
    movq (%r12), %rax       # a[i]
    addq %rax, %rbx
    movq %rbx, (%r13)       # out[i]
    addq $8, %r12
    addq $8, %r13
    incq %r9
    cmpq %rcx, %r9
    jl .Lscalar_iter

.Ldone:
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
