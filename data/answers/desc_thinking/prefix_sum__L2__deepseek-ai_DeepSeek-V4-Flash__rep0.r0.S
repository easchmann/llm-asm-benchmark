.globl prefix_sum
.type prefix_sum, @function
.text

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    testq %rdi, %rdi
    jle .Ldone              # n <= 0, nothing to do (but n >= 1 guaranteed)

    # Handle small n (n < 8) with scalar loop
    cmpq $8, %rdi
    jl .Lscalar

    # Vectorized path for n >= 8
    # We'll process 8 elements per iteration with AVX2
    xorl %ecx, %ecx         # i = 0
    vpxor %ymm0, %ymm0, %ymm0   # running sum vector (zeroed)

.Lvector_loop:
    # Load 8 elements from a[i..i+7]
    vmovdqu (%rsi,%rcx,8), %ymm1
    # Add to running sum
    vpaddq %ymm1, %ymm0, %ymm0
    # Store to out[i..i+7]
    vmovdqu %ymm0, (%rdx,%rcx,8)
    addq $8, %rcx
    cmpq %rcx, %rdi
    jg .Lvector_loop

    # Handle remaining elements (if any) — scalar tail loop
.Ltail:
    # Check if any remain
    cmpq %rcx, %rdi
    jle .Ldone
    # Compute scalar running sum from the last full vector's last element (out[rcx-1])
    # But we need to continue from the previous accumulated value.
    # The easiest: recompute scalar from the vector's last store.
    # Since out[rcx-1] is already the accumulated sum for the last full vector element,
    # we continue from there.
    movq -8(%rdx,%rcx,8), %rax   # current accumulated sum (last stored)
.Lscalar_tail:
    movq (%rsi,%rcx,8), %r8
    addq %r8, %rax
    movq %rax, (%rdx,%rcx,8)
    incq %rcx
    cmpq %rcx, %rdi
    jg .Lscalar_tail
    jmp .Ldone

.Lscalar:
    # Scalar path for n < 8: simple linear
    xorl %ecx, %ecx
    xorl %r8d, %r8d         # sum = 0
.Lscalar_loop:
    movq (%rsi,%rcx,8), %rax
    addq %rax, %r8
    movq %r8, (%rdx,%rcx,8)
    incq %rcx
    cmpq %rcx, %rdi
    jg .Lscalar_loop
.Ldone:
    ret
.size prefix_sum, .-prefix_sum
