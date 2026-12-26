.text
.globl prefix_sum
# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    # Move arguments to safe registers
    mov %rdi, %rcx          # n in rcx (loop counter)
    mov %rsi, %r8           # a pointer
    mov %rdx, %r9           # out pointer
    xor %r10d, %r10d        # running sum = 0 (in r10)

    # If n < 4, go to scalar loop
    cmp $4, %rcx
    jl .Lscalar

    # Main loop processing 4 elements at a time
.Lvector_loop:
    vmovdqu (%r8), %ymm0        # load 4 longs from a

    # Compute local prefix sum of the 4 elements
    vpslldq $8, %ymm0, %ymm1    # shift left by 8 bytes -> [0, a0, a1, a2]
    vpaddq %ymm0, %ymm1, %ymm1  # [a0, a0+a1, a1+a2, a2+a3]
    vpslldq $16, %ymm1, %ymm2   # shift left by 16 bytes -> [0, 0, a0, a0+a1]
    vpaddq %ymm1, %ymm2, %ymm2  # local prefix: [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add the running sum to each element
    vpbroadcastq %r10, %ymm3    # broadcast running sum to all lanes
    vpaddq %ymm3, %ymm2, %ymm4  # result for this block

    vmovdqu %ymm4, (%r9)        # store 4 prefix sums

    # Update running sum with total of this block (last element of ymm2)
    vpermq $0xFF, %ymm2, %ymm3  # duplicate last element to all lanes
    vmovq %xmm3, %rax           # rax = sum of this block
    add %rax, %r10              # running sum += block sum

    # Advance pointers
    add $32, %r8
    add $32, %r9
    sub $4, %rcx
    cmp $4, %rcx
    jge .Lvector_loop

    # Handle remaining elements (0 to 3)
.Lscalar:
    test %rcx, %rcx
    je .Ldone
.Lscalar_loop:
    mov (%r8), %rax             # load next element
    add %r10, %rax              # add running sum
    mov %rax, (%r9)             # store prefix sum
    mov %rax, %r10              # update running sum
    add $8, %r8
    add $8, %r9
    dec %rcx
    jnz .Lscalar_loop

.Ldone:
    ret
