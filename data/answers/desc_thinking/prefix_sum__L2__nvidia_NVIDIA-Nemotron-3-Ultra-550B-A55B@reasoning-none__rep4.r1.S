#include <linux/unistd.h>

.text
.global prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    # RDI = n (count)
    # RSI = a (input pointer)
    # RDX = out (output pointer)

    test %rdi, %rdi
    jle .Lreturn

    # Prologue: save callee-saved registers we will use
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rsi, %r12        # r12 = input pointer (a)
    mov %rdx, %r13        # r13 = output pointer (out)
    mov %rdi, %r14        # r14 = n
    xor %rbp, %rbp        # rbp = running sum (carry) = 0

    # Check if we have at least 4 elements for vectorized loop
    cmp $4, %r14
    jl .Lscalar_loop

    # Align output pointer to 32-byte boundary for aligned stores (optional but good)
    # We will use unaligned loads/stores (vmovdqu) so strict alignment not required,
    # but we handle the misaligned start by processing scalar elements until 32-byte aligned.
    mov %r13, %rax
    and $31, %rax
    jz .Laligned_start

    # Misaligned: process scalar elements until out is 32-byte aligned
    # rax = out % 32 (bytes). Need (32 - rax) bytes to align.
    # Number of elements = (32 - rax) / 8
    neg %rax
    add $32, %rax
    shr $3, %rax          # rax = number of scalar elements to align
    cmp %r14, %rax
    cmova %r14, %rax      # don't process more than n
    test %rax, %rax
    jz .Laligned_start

    mov %rax, %r15        # save count in r15
.Lalign_loop:
    mov (%r12), %rbx
    add %rbp, %rbx
    mov %rbx, (%r13)
    mov %rbx, %rbp
    add $8, %r12
    add $8, %r13
    dec %r15
    jnz .Lalign_loop
    sub %rax, %r14        # subtract processed count from n

.Laligned_start:
    # Vectorized loop: process 4 elements per iteration (2x 128-bit pairs)
    # We use AVX2 256-bit loads/stores for memory throughput,
    # but compute prefix sum on 128-bit lanes (2 elements each) using SSE2/AVX instructions.
    
    # Broadcast current carry (rbp) to xmm1 for adding to first lane
    vmovq %rbp, %xmm1
    vpbroadcastq %xmm1, %xmm1

.Lvector_loop:
    # Load 4 elements (32 bytes) into ymm2
    vmovdqu (%r12), %ymm2
    add $32, %r12

    # Extract low 128 bits (elements 0,1) -> xmm2
    # Extract high 128 bits (elements 2,3) -> xmm3
    vextracti128 $0, %ymm2, %xmm2
    vextracti128 $1, %ymm2, %xmm3

    # --- Process Low Pair (xmm2: a0, a1) ---
    # Inclusive scan of 2 elements:
    # xmm4 = xmm2 shifted right by 1 qword (8 bytes) -> [0, a0]
    vmovdqa %xmm2, %xmm4
    vpalignr $8, %xmm2, %xmm4, %xmm4
    # xmm2 += xmm4 -> [a0, a0+a1]
    vpaddq %xmm4, %xmm2, %xmm2
    # Add carry (from previous iteration)
    vpaddq %xmm1, %xmm2, %xmm2
    # Store to output
    vmovdqu %xmm2, (%r13)
    add $16, %r13
    # Update carry = last element of this pair (a0+a1+old_carry)
    vpextrq $1, %xmm2, %rbp
    vmovq %rbp, %xmm1
    vpbroadcastq %xmm1, %xmm1

    # --- Process High Pair (xmm3: a2, a3) ---
    vmovdqa %xmm3, %xmm4
    vpalignr $8, %xmm3, %xmm4, %xmm4
    vpaddq %xmm4, %xmm3, %xmm3
    vpaddq %xmm1, %xmm3, %xmm3
    vmovdqu %xmm3, (%r13)
    add $16, %r13
    vpextrq $1, %xmm3, %rbp
    vmovq %rbp, %xmm1
    vpbroadcastq %xmm1, %xmm1

    sub $4, %r14
    cmp $4, %r14
    jge .Lvector_loop

.Lvector_done:
    # Scalar cleanup for remaining 0-3 elements
    test %r14, %r14
    jz .Ldone

.Lscalar_loop:
    mov (%r12), %rbx
    add %rbp, %rbx
    mov %rbx, (%r13)
    mov %rbx, %rbp
    add $8, %r12
    add $8, %r13
    dec %r14
    jnz .Lscalar_loop

.Ldone:
    # Epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
.Lreturn:
    ret

.size prefix_sum, .-prefix_sum
