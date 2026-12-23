.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r14        # n
    movq    %rsi, %rbp        # sorted
    movq    %rdx, %rbx        # q
    movq    %rcx, %r12        # keys
    movq    %r8,  %r13        # idx

    # Compute batch count (q/4) and remainder (q%4)
    movq    %rbx, %r15        # r15 = q
    shrq    $2, %rbx          # rbx = q / 4 (batch counter)
    andq    $3, %r15          # r15 = q % 4 (remainder counter)

    # Initialize constants
    vpcmpeqq %ymm11, %ymm11, %ymm11   # ymm11 = all-ones (for gather mask, inversion, blending)
    vpbroadcastq %r14, %ymm9          # ymm9 = broadcast(n)  (initial high)
    vmovdqa .LC1(%rip), %ymm10        # ymm10 = {1,1,1,1}    (constant 1)

    # Main vector loop: process 4 keys per iteration
    testq   %rbx, %rbx
    jz      2f                          # Skip if no full batches

1:  # Vector batch loop
    vmovdqu (%r12), %ymm0             # Load 4 keys from keys[]
    vpxor   %ymm1, %ymm1, %ymm1         # ymm1 = low  = 0
    vmovdqa %ymm9, %ymm2                # ymm2 = high = n

    # Binary search inner loop (while any low < high)
3:
    vpaddq  %ymm1, %ymm2, %ymm3         # ymm3 = low + high
    vpsrlq  $1, %ymm3, %ymm3            # ymm3 = mid = (low+high) >> 1
    vpgatherqq 0(%rbp,%ymm3,8), %ymm11, %ymm4  # ymm4 = sorted[mid] (mask=all ones)

    # mask = (sorted[mid] >= key)  <=>  NOT (key > sorted[mid])
    vpcmpgtq %ymm4, %ymm0, %ymm5        # ymm5 = (key > sorted[mid]) ? -1 : 0
    vpxor   %ymm11, %ymm5, %ymm5        # ymm5 = mask_ge (sorted[mid] >= key)

    # high = mask_ge ? mid : high
    vpand   %ymm3, %ymm5, %ymm12        # ymm12 = mid & mask
    vpandn  %ymm5, %ymm2, %ymm8         # ymm8 = high & ~mask
    vpor    %ymm12, %ymm8, %ymm2        # ymm2 = new high

    # low = mask_ge ? low : mid + 1
    vpaddq  %ymm10, %ymm3, %ymm7        # ymm7 = mid + 1
    vpand   %ymm1, %ymm5, %ymm12        # ymm12 = low & mask
    vpandn  %ymm5, %ymm7, %ymm8         # ymm8 = (mid+1) & ~mask
    vpor    %ymm12, %ymm8, %ymm1        # ymm1 = new low

    # Check loop condition: any(high > low) ?
    vpcmpgtq %ymm1, %ymm2, %ymm5        # ymm5 = (high > low) ? -1 : 0
    vpmovmskb %ymm5, %eax
    testl   %eax, %eax
    jnz     3b                          # Repeat if any lane active

    # Store results (low == high)
    vmovdqu %ymm1, (%r13)

    addq    $32, %r12                   # Advance keys pointer
    addq    $32, %r13                   # Advance idx pointer
    decq    %rbx
    jnz     1b

2:  # Remainder loop (scalar, 1-3 keys)
    testq   %r15, %r15
    jz      4f

5:  # Scalar loop for remainder keys
    movq    (%r12), %rax                # Load key
    xorq    %rcx, %rcx                  # low = 0
    movq    %r14, %rdx                  # high = n

6:  # Branchless scalar binary search
    movq    %rcx, %rsi
    addq    %rdx, %rsi
    shrq    %rsi                        # mid = (low+high)/2
    movq    (%rbp,%rsi,8), %rdi         # sorted[mid]
    cmpq    %rdi, %rax                  # key - sorted[mid]
    leaq    1(%rsi), %rdi               # mid + 1
    cmovg   %rdi, %rcx                  # if key > sorted[mid]  low = mid+1
    cmovle  %rsi, %rdx                  # else                  high = mid
    cmpq    %rcx, %rdx
    ja      6b                          # while (low < high)

    movq    %rcx, (%r13)                # Store result
    addq    $8, %r12
    addq    $8, %r13
    decq    %r15
    jnz     5b

4:  # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lower_bound, .-lower_bound

.section .rodata
.align 32
.LC1:
    .quad 1, 1, 1, 1
