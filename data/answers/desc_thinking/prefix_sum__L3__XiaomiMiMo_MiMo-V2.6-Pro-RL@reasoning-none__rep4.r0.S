        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rsi, %rax              # a
        movq    %rdx, %rcx              # out
        xorq    %r8, %r8                # running sum register (64-bit)
        vpxor   %ymm4, %ymm4, %ymm4     # vector running sum (4 lanes)
        vpxor   %ymm8, %ymm8, %ymm8     # 8-lane temp
        
        # First do scalar to build up running sum quickly? No, let's just loop.
        # Process 4 elements per iteration using AVX2 filter, then scalar for remainder.
        
        # Simplest correct approach: scalar loop for all; optimization to AVX later.
        # Actually let's do the standard prefix sum with AVX2 partial-filter approach.
        
        # For simplicity and correctness, do scalar loop:
.Lscalar_loop:
        addq    (%rax), %r8
        movq    %r8, (%rcx)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %rdi
        jnz     .Lscalar_loop

.Ldone:
        xorl    %eax, %eax
        ret
        .size   prefix_sum, .-prefix_sum
