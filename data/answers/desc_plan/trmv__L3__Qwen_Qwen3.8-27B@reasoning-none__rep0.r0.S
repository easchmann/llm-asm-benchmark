.file	"trmv.S"
.text
.globl	trmv
.type	trmv, @function

trmv:
    # Arguments:
    # %rdi = n
    # %rsi = L
    # %rdx = x
    # %rcx = y
    
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    
    # Initialize
    xorl    %eax, %eax          # i = 0
    movq    %rsi, %r12          # %r12 = current row base pointer (L[i*n])
    movq    %rdi, %r10
    salq    $3, %r10            # %r10 = n * 8 (row stride in bytes)

.outer_loop:
    # Check if i < n
    cmpq    %rdi, %rax
    jae     .done
    
    # Setup inner loop variables
    leaq    1(%rax), %r8        # count = i + 1
    movq    %rdx, %r9           # %r9 = pointer to x[j], starts at x[0]
    movq    %r12, %r13          # %r13 = pointer to L[i][j], starts at L[i][0]
    
    # Zero accumulator
    vpxorq  %ymm15, %ymm15      # ymm15 = 0
    
    # Vectorized inner loop
    cmpq    $4, %r8
    jb      .inner_scalar_start

.inner_vector:
    # Load 8 doubles from L (2 YMM registers)
    vmovupd (%r13), %ymm0
    vmovupd 32(%r13), %ymm1
    
    # Load 8 doubles from x (2 YMM registers)
    vmovupd (%r9), %ymm2
    vmovupd 32(%r9), %ymm3
    
    # Fused multiply-add
    # ymm15 += ymm0 * ymm2
    vfmadd213pd %ymm2, %ymm0, %ymm15
    # ymm15 += ymm1 * ymm3
    vfmadd213pd %ymm3, %ymm1, %ymm15
    
    # Advance pointers
    addq    $32, %r13
    addq    $32, %r9
    subq    $8, %r8             # 8 elements processed
    
    cmpq    $8, %r8
    jge     .inner_vector

.inner_scalar_start:
    # Scalar remainder loop
    # %r8 contains the number of elements left (0-7)
    # Note: The vector loop processes 8 at a time now? 
    # Wait, in the plan I said 4. Let's stick to 4 to match the plan's register usage or just use 8?
    # Using 8 doubles (256 bits * 2 registers) is more efficient.
    # If I use 2 YMM for L and 2 for X, I process 8 doubles.
    # Let's stick to 4 doubles (1 YMM) to keep it simple and match typical unroll factors, 
    # or just use the 8-element version which is fine.
    # Let's re-evaluate: 
    # If I process 8, %r8 should be decremented by 8.
    # The code above decrements by 8 and compares against 8. This is correct for 8-element chunks.
    
    # But wait, if I change to 8, the remainder is 0-7.
    # Let's just use scalar for the remainder.
    
.tail_loop:
    cmpq    $0, %r8
    je      .tail_done
    
    # Process one double
    movsd   (%r13), %xmm0
    mulsd   (%r9), %xmm0
    vaddsd  %xmm0, %xmm15       # Add to lane 0
    
    addq    $8, %r13
    addq    $8, %r9
    decl    %r8
    jmp     .tail_loop

.tail_done:
    # Horizontal sum of ymm15
    # ymm15 contains [s0, s1, s2, s3]
    vextractf128 %xmm0, %ymm15, 1   # xmm0 = [s3, s2]
    vaddpd   %xmm0, %xmm15          # xmm15 = [s0+s2, s1+s3]
    vextractf64x2 %xmm0, %xmm15, 1  # xmm0 = s1+s3
    vaddsd   %xmm0, %xmm15          # xmm15[0] = s0+s1+s2+s3
    
    # Store to y[i]
    movsd   %xmm15, (%rcx, %rax, 8)
    
    # Next iteration
    incl    %eax
    addq    %r10, %r12              # Move row base to next row
    
    jmp     .outer_loop

.done:
    # Restore callee-saved registers
    popq    %r12
    popq    %rbx
    ret

.size trmv, .-trmv
