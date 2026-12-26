.section .text
.globl prefix_sum
.type prefix_sum, @function
# void prefix_sum(long n, const long *a, long *out)
# System V AMD64 ABI:
#   RDI = n
#   RSI = a
#   RDX = out
prefix_sum:
    # Prologue: save callee-saved registers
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
    # This allows the vector loop to use aligned stores (vmovdqa).
    # ---------------------------------------------------------------------
    movq %r14, %rax
    andq $31, %rax         # rax = out % 32
    testq %rax, %rax
    jz .Lvector_loop       # already aligned

    # Number of bytes to next 32-byte boundary
    negq %rax
    addq $32, %rax
    shrq $3, %rax          # rax = number of long elements to align
    cmpq %r12, %rax
    cmova %r12, %rax       # rax = min(elements_to_align, n)
    testq %rax, %rax
    jz .Lvector_loop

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
    # We maintain the running sum in xmm15 (broadcast to 4 lanes).
    # ---------------------------------------------------------------------
.Lvector_loop:
    vpxor %xmm15, %xmm15, %xmm15   # xmm15 = 0 (carry vector)

    movq %r12, %rax
    shrq $2, %rax                  # rax = n / 4
    testq %rax, %rax
    jz .Lscalar_epilogue

    movq %r13, %rsi                # src
    movq %r14, %rdi                # dst
    addq %r12, %r12                # r12 = n*2 (for leftover calc later)
    salq $3, %r12                  # r12 = n*8 = total bytes (reuse r12 as end pointer base)

.Lvec_body:
    # Load 4 elements
    vmovdqu (%rsi), %ymm0
    # Add carry from previous iteration (broadcast across 4 lanes)
    vpaddq %xmm15, %xmm0, %xmm0    # add carry to low 2 lanes
    vextracti128 $1, %ymm0, %xmm1
    vpaddq %xmm15, %xmm1, %xmm1    # add carry to high 2 lanes
    vinserti128 $1, %xmm1, %ymm0, %ymm0

    # Inclusive scan within the 4-element vector
    # Step 1: add adjacent pairs (distance 8 bytes = 1 element)
    vmovdqa %ymm0, %ymm1
    vpsrlq $8*1, %ymm1, %ymm1      # shift right by 1 element (64 bits)
    vpaddq %ymm1, %ymm0, %ymm0

    # Step 2: add distance 2 elements
    vmovdqa %ymm0, %ymm1
    vpsrlq $8*2, %ymm1, %ymm1      # shift right by 2 elements
    vpaddq %ymm1, %ymm0, %ymm0

    # Now ymm0 holds inclusive prefix sums for this chunk, but without
    # the carry from previous chunks. The last element of ymm0 is the
    # sum of this chunk. Broadcast it to xmm15 for next iteration.
    vpermq $0xFF, %ymm0, %ymm1     # broadcast last element (index 3) to all lanes
    vmovq %xmm1, %xmm15            # xmm15 = broadcasted sum for next carry

    # Store result
    vmovdqa %ymm0, (%rdi)

    addq $32, %rsi
    addq $32, %rdi
    decq %rax
    jnz .Lvec_body

    # Update remaining element count
    shrq $3, %r12                  # r12 = total_bytes / 8 = original n
    andq $3, %r12                  # r12 = n % 4 (remaining elements)

    # ---------------------------------------------------------------------
    # Scalar epilogue: handle remaining 0-3 elements.
    # ---------------------------------------------------------------------
.Lscalar_epilogue:
    testq %r12, %r12
    jz .Ldone

    # Extract the carry (last prefix sum) from xmm15
    vmovq %xmm15, %rbp

.Lscalar_loop:
    movq (%rsi), %rbx
    addq %rbp, %rbx
    movq %rbx, (%rdi)
    movq %rbx, %rbp
    addq $8, %rsi
    addq $8, %rdi
    decq %r12
    jnz .Lscalar_loop

.Ldone:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size prefix_sum, .-prefix_sum
