.section .text
.globl prefix_sum
.type prefix_sum, @function
# void prefix_sum(long n, const long *a, long *out)
# System V AMD64 ABI:
#   RDI = n
#   RSI = a
#   RDX = out
prefix_sum:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        # r12 = n (element count)
    movq %rsi, %r13        # r13 = a (input array pointer)
    movq %rdx, %r14        # r14 = out (output array pointer)

    testq %r12, %r12
    je .Ldone              # n >= 1 per spec, but handle gracefully

    # ---------------------------------------------------------------------
    # Scalar prologue: process elements until 'out' is 32-byte aligned.
    # ---------------------------------------------------------------------
    movq %r14, %rax
    andq $31, %rax         # rax = out % 32
    testq %rax, %rax
    jz .Lvector_setup      # already aligned

    # Number of elements to next 32-byte boundary
    negq %rax
    addq $32, %rax
    shrq $3, %rax          # rax = number of long elements to align
    cmpq %r12, %rax
    cmova %r12, %rax       # rax = min(elements_to_align, n)
    testq %rax, %rax
    jz .Lvector_setup

    movq %rax, %r15        # r15 = scalar_count
    xorq %rbp, %rbp        # rbp = running sum (carry)
    movq %r13, %rsi        # src pointer
    movq %r14, %rdi        # dst pointer

.Lscalar_prologue:
    movq (%rsi), %rbx
    addq %rbp, %rbx
    movq %rbx, (%rdi)
    movq %rbx, %rbp
    addq $8, %rsi
    addq $8, %rdi
    decq %r15
    jnz .Lscalar_prologue

    subq %rax, %r12        # n -= scalar_count
    jz .Ldone

    # ---------------------------------------------------------------------
    # Vectorized loop: process 4 elements (32 bytes) per iteration using AVX2.
    # ---------------------------------------------------------------------
.Lvector_setup:
    vpxor %xmm15, %xmm15, %xmm15   # xmm15 = 0 (carry vector, low 64 bits used)

    movq %r12, %rax
    shrq $2, %rax                  # rax = n / 4 (vector iterations)
    testq %rax, %rax
    jz .Lscalar_epilogue_setup

    movq %r13, %rsi                # src pointer
    movq %r14, %rdi                # dst pointer

    # Save original n for remainder calculation
    movq %r12, %r15                # r15 = original n

.Lvec_body:
    # Load 4 elements (unaligned load is safe)
    vmovdqu (%rsi), %ymm0

    # Add carry from previous iteration to all 4 lanes
    vpbroadcastq %xmm15, %ymm1     # broadcast carry to all 4 lanes
    vpaddq %ymm1, %ymm0, %ymm0     # ymm0 = loaded + carry

    # Inclusive scan within the 4-element vector (Blelloch scan)
    # Step 1: add adjacent pairs (stride 1)
    vmovdqa %ymm0, %ymm1
    vpsllq $8, %ymm1, %ymm1        # shift left by 1 element (64 bits) - lanes don't cross 128-bit boundary
    vpaddq %ymm1, %ymm0, %ymm0

    # Step 2: add stride 2
    vmovdqa %ymm0, %ymm1
    vpsllq $16, %ymm1, %ymm1       # shift left by 2 elements (128 bits)
    vpaddq %ymm1, %ymm0, %ymm0

    # Now ymm0 holds inclusive prefix sums for this chunk.
    # Extract the last element (lane 3) for next carry.
    vpermq $0xFF, %ymm0, %ymm1     # broadcast lane 3 (index 3) to all lanes
    vmovq %xmm1, %xmm15            # xmm15 = sum of this chunk (low 64 bits)

    # Store result (aligned store since we aligned prologue)
    vmovdqa %ymm0, (%rdi)

    addq $32, %rsi
    addq $32, %rdi
    decq %rax
    jnz .Lvec_body

    # ---------------------------------------------------------------------
    # Scalar epilogue: handle remaining 0-3 elements.
    # ---------------------------------------------------------------------
.Lscalar_epilogue_setup:
    # Calculate remainder: r15 = n % 4
    andq $3, %r15
    testq %r15, %r15
    jz .Ldone

    # Extract the carry (last prefix sum) from xmm15
    vmovq %xmm15, %rbp

.Lscalar_epilogue:
    movq (%rsi), %rbx
    addq %rbp, %rbx
    movq %rbx, (%rdi)
    movq %rbx, %rbp
    addq $8, %rsi
    addq $8, %rdi
    decq %r15
    jnz .Lscalar_epilogue

.Ldone:
    # vzeroupper is good practice after AVX code before legacy SSE/calar code
    vzeroupper
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size prefix_sum, .-prefix_sum
