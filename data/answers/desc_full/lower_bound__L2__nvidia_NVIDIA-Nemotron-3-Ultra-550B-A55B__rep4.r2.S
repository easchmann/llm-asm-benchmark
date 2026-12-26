.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Allocate stack space for temporary mid storage (32 bytes)
    subq    $32, %rsp

    # Move arguments to callee-saved registers
    movq    %rdi, %r13          # n
    movq    %rsi, %rbx          # sorted
    movq    %rdx, %r14          # q
    movq    %rcx, %rbp          # keys
    movq    %r8,  %r12          # idx

    # Compute number of full 4-element vectors
    movq    %r14, %rax
    shrq    $2, %rax
    movq    %rax, %r15          # vector loop counter
    testq   %r15, %r15
    jz      1f                  # skip vector loop if q < 4

    # Set up constants in YMM registers
    vpxor   %ymm10, %ymm10, %ymm10          # ymm10 = 0
    vpcmpeqq %ymm8, %ymm8, %ymm8            # ymm8 = all ones
    movq    $1, %rax
    vpbroadcastq %rax, %ymm9                # ymm9 = 1
    vpbroadcastq %r13, %ymm11               # ymm11 = n

2:  # vector_loop: process 4 keys at a time
    vmovdqu (%rbp), %ymm3                   # load 4 keys
    vmovdqa %ymm10, %ymm0                   # low = 0
    vmovdqa %ymm11, %ymm1                   # high = n
    vmovdqa %ymm8, %ymm7                    # active = all ones

3:  # binary_search_loop
    vptest  %ymm7, %ymm7
    jz      4f                              # exit if no active lanes

    # mid = low + (high - low) / 2
    vpsubq  %ymm0, %ymm1, %ymm2             # high - low
    vpsrlq  $1, %ymm2, %ymm2                # (high - low) / 2
    vpaddq  %ymm0, %ymm2, %ymm2             # mid = low + (high - low)/2

    # Load sorted[mid] for each lane using scalar loads (avoid vpgatherqq)
    vmovdqu %ymm2, (%rsp)                   # store mid to stack
    movq    (%rsp), %r8
    movq    8(%rsp), %r9
    movq    16(%rsp), %r10
    movq    24(%rsp), %r11
    movq    (%rbx, %r8, 8), %r8
    movq    (%rbx, %r9, 8), %r9
    movq    (%rbx, %r10, 8), %r10
    movq    (%rbx, %r11, 8), %r11
    movq    %r8, (%rsp)
    movq    %r9, 8(%rsp)
    movq    %r10, 16(%rsp)
    movq    %r11, 24(%rsp)
    vmovdqu (%rsp), %ymm4                   # ymm4 = sorted[mid]

    # Compare: mask_lt = (keys > sorted_mid)
    vpcmpgtq %ymm4, %ymm3, %ymm5            # mask_lt = keys > sorted_mid
    # mask_ge = ~mask_lt
    vpxor   %ymm5, %ymm8, %ymm6             # mask_ge = ~mask_lt

    # Apply active mask
    vpand   %ymm7, %ymm6, %ymm6             # mask_ge_active
    vpand   %ymm7, %ymm5, %ymm5             # mask_lt_active

    # Update high = blend(high, mid, mask_ge_active)
    vpand   %ymm6, %ymm2, %ymm13            # tmp = mask_ge_active & mid
    vpandn  %ymm6, %ymm1, %ymm14            # tmp = ~mask_ge_active & high
    vpor    %ymm13, %ymm14, %ymm1           # high = blended

    # Update low = blend(low, mid+1, mask_lt_active)
    vpaddq  %ymm2, %ymm9, %ymm13            # mid + 1
    vpand   %ymm5, %ymm13, %ymm14           # tmp = mask_lt_active & (mid+1)
    vpandn  %ymm5, %ymm0, %ymm13            # tmp = ~mask_lt_active & low
    vpor    %ymm14, %ymm13, %ymm0           # low = blended

    # Update active = (high > low)
    vpcmpgtq %ymm0, %ymm1, %ymm7
    jmp     3b

4:  # vector_done: store results
    vmovdqu %ymm0, (%r12)

    addq    $32, %rbp                       # advance keys pointer
    addq    $32, %r12                       # advance idx pointer
    decq    %r15
    jnz     2b

1:  # scalar_loop: handle remainder (q % 4)
    movq    %r14, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      5f

6:  # scalar binary search for one key
    movq    (%rbp), %rax                    # key
    xorq    %rdx, %rdx                      # low = 0
    movq    %r13, %rsi                      # high = n

7:
    cmpq    %rdx, %rsi
    jle     8f                              # if low >= high, done
    movq    %rsi, %rdi
    subq    %rdx, %rdi
    shrq    $1, %rdi
    addq    %rdx, %rdi                      # mid = low + (high - low)/2
    movq    (%rbx, %rdi, 8), %r8            # sorted[mid]
    cmpq    %r8, %rax
    jle     9f                              # if key <= sorted[mid]
    leaq    1(%rdi), %rdx                   # low = mid + 1
    jmp     7b

9:
    movq    %rdi, %rsi                      # high = mid
    jmp     7b

8:
    movq    %rdx, (%r12)                    # store index
    addq    $8, %rbp
    addq    $8, %r12
    decq    %rcx
    jnz     6b

5:  # done
    addq    $32, %rsp                       # deallocate temporary stack space
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    retq

.size lower_bound, .-lower_bound
