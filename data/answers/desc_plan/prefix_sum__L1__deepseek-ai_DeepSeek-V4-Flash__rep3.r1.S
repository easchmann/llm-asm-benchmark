    .text
    .globl prefix_sum

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    pushq %rbx
    movq %rdi, %r10       # Save n in r10
    movq $0, %rbx         # rbx = 0 (scalar prefix sum)

    # Compute vec_count = n / 4 and rem = n % 4
    movq %r10, %rax
    shrq $2, %rax         # rax = n/4 (vec_count)
    movq %r10, %rcx
    andq $3, %rcx         # rcx = n%4 (rem)

    testq %rax, %rax
    jz .Lscalar_loop      # If no vectors, go to scalar

    # Vector loop: process groups of 4 longs with AVX2
    xorl %r8d, %r8d       # r8 = vector index
    movq %rax, %r11       # save vec_count in r11 (since rax will be used for sum)
.Lvector_loop:
    # Load 4 longs from a (each element is 8 bytes, 4 elements = 32 bytes)
    vmovdqu (%rsi,%r8,32), %ymm1   # 32 bytes per vector index

    # Compute prefix within this vector (4 lanes)
    # Step 1: copy ymm1 to ymm2
    vmovdqa %ymm1, %ymm2

    # Shift ymm1 left by 8 bytes (i.e., right in the mathematical sense for prefix)
    vpslldq $8, %ymm2, %ymm3   # ymm3 = [0, a[0], a[1], a[2]]
    vpaddq %ymm3, %ymm1, %ymm1 # ymm1 = [a[0], a[0]+a[1], a[1]+a[2], a[2]+a[3]]

    # Shift ymm1 left by 16 bytes
    vpslldq $16, %ymm1, %ymm3   # ymm3 = [0, 0, a[0], a[0]+a[1]]
    vpaddq %ymm3, %ymm1, %ymm1 # ymm1 = [a[0], a[0]+a[1], a[0]+a[1]+a[2], a[0]+a[1]+a[2]+a[3]]

    # Add scalar base (rbx) to all lanes
    vmovq %rbx, %xmm4      # Move scalar to low lane
    vpbroadcastq %xmm4, %ymm4   # Broadcast to all 4 lanes
    vpaddq %ymm4, %ymm1, %ymm1 # Add base to prefix

    # Store result to out
    vmovdqu %ymm1, (%rdx,%r8,32)

    # Update scalar base: sum of the 4 elements in this vector
    movq %rbx, %rax
    addq (%rsi,%r8,32), %rax      # + a[0]
    addq 8(%rsi,%r8,32), %rax     # + a[1]
    addq 16(%rsi,%r8,32), %rax    # + a[2]
    addq 24(%rsi,%r8,32), %rax    # + a[3]
    movq %rax, %rbx

    incq %r8
    cmpq %r11, %r8        # Compare with vec_count (saved in r11)
    jl .Lvector_loop

.Lscalar_loop:
    testq %rcx, %rcx
    jz .Ldone            # If rem == 0, done

    # Scalar remainder loop: process remaining rem elements (1-3)
    xorl %r9d, %r9d
.Lscalar_iter:
    movq (%rsi,%r9,8), %rax
    addq %rax, %rbx
    movq %rbx, (%rdx,%r9,8)
    incq %r9
    cmpq %rcx, %r9
    jl .Lscalar_iter

.Ldone:
    popq %rbx
    vzeroupper           # Clear upper parts of YMM registers (good practice)
    ret
