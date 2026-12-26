.text
.globl nrm2
.type nrm2, @function

nrm2:
    # Arguments:
    # rdi: long n
    # rsi: const double *x
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Check for small n (scalar path for n < 8)
    cmpq $8, %rdi
    jl .scalar_path

    # --- Vectorized Path ---
    # Accumulators for 4-packed double sums
    vpxor %ymm8, %ymm8, %ymm8   # acc0
    vpxor %ymm9, %ymm9, %ymm9   # acc1
    vpxor %ymm10, %ymm10, %ymm10 # acc2
    vpxor %ymm11, %ymm11, %ymm11 # acc3
    
    movq %rdi, %rcx
    movq %rdi, %rdx
    andq $-8, %rcx              # rounded down (multiple of 8)
    
    testq %rcx, %rcx
    jz .loop_end_skip           # if n < 8 essentially handled above, but logic check
    
    # Process 8 doubles per iteration (2 AVX2 vectors)
    movq %rcx, %rbx
    shrq $3, %rbx               # number of 8-element blocks

.vector_loop:
    vmovupd (%rsi), %ymm0        # Load x[i..i+3]
    vmovupd 32(%rsi), %ymm1      # Load x[i+4..i+7]
    
    vmulpd %ymm0, %ymm0, %ymm0   # square
    vmulpd %ymm1, %ymm1, %ymm1
    
    vaddpd %ymm0, %ymm8, %ymm8   # acc0 += x[i]^2
    vaddpd %ymm1, %ymm9, %ymm9   # acc1 += x[i+4]^2
    
    addq $64, %rsi
    decq %rbx
    jnz .vector_loop

.loop_end_skip:
    # Process remainder using a second loop of 4 if needed?
    # We did multiples of 8. Remainder is (rdi % 8).
    # Since we did (rdi & -8), the number of processed elements is actually `rcx`.
    
    movq %rdi, %rcx
    subq %rdi, %rcx             # wait, %rdx was n, %rcx was n.
    
    # Let's find the tail count
    movq %rdi, %rcx
    andq $7, %rcx               # remainder count (0 to 7)
    testq %rcx, %rcx
    jz .pre_final_sum
    
    # Process remainder with scalar loop
.tail_loop:
    vmovsd (%rsi), %xmm0
    vmulsd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm8, %xmm8
    addq $8, %rsi
    decq %rcx
    jnz .tail_loop

.pre_final_sum:
    # Combine ymm accumulators into one ymm8
    vaddpd %ymm9, %ymm8, %ymm8
    vaddpd %ymm10, %ymm8, %ymm8
    vaddpd %ymm11, %ymm8, %ymm8
    
    # Horizontal reduction of ymm8
    vextractf128 $1, %ymm8, %xmm9   # get upper 2 doubles
    vaddpd %xmm9, %xmm8, %xmm8      # add upper to lower -> 2 doubles
    vunpckhpd %xmm8, %xmm8, %xmm9   # shuffle to get second double into lower lane
    vaddsd %xmm9, %xmm8, %xmm8      # add -> single double in lower lane
    
    vsqrtsd %xmm8, %xmm8, %xmm8
    
    vmovapd %xmm8, %xmm0
    jmp .epilogue

.scalar_path:
    vxorpd %xmm0, %xmm0, %xmm0  # accumulator
    
.scalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    addq $8, %rsi
    decq %rdi
    jnz .scalar_loop
    
    vsqrtsd %xmm0, %xmm0, %xmm0

.epilogue:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
