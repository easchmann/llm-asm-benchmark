.text
.globl syrk
.type syrk, @function

syrk:
    # System V AMD64 ABI:
    # %rdi = n
    # %rsi = m
    # %rdx = alpha (double bits)
    # %rcx = beta (double bits)
    # %r8  = C (double*)
    # %r9  = A (const double*)
    #
    # C is n x n, A is n x m, both row-major.
    # Compute C_lower = beta * C_lower + alpha * (A * A^T)_lower

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load alpha and beta into XMM registers
    # alpha is in %rdx (double bits)
    # beta is in %rcx (double bits)
    movq    %rdx, %xmm0   # alpha in xmm0
    movq    %rcx, %xmm1   # beta in xmm1

    # Save inputs to callee-saved registers
    movq    %rdi, %r13    # r13 = n
    movq    %rsi, %r14    # r14 = m
    movq    %r8,  %r12    # r12 = C_base
    movq    %r9,  %r15    # r15 = A_base

    # Precompute strides in bytes
    # C_stride = n * 8
    # A_stride = m * 8
    movq    %r13, %r10
    salq    $3, %r10      # r10 = C_stride
    movq    %r14, %r11
    salq    $3, %r11      # r11 = A_stride

    # Outer loop: i from 0 to n-1
    xorl    %edi, %edi    # i = 0

outer_loop:
    cmpq    %r13, %rdi
    jge     end_outer     # if i >= n, exit

    # Compute A[i] pointer: A_base + i * A_stride
    movq    %rdi, %rax
    imulq   %r11, %rax    # rax = i * A_stride
    addq    %r15, %rax    # rax = &A[i][0]
    movq    %rax, %r8     # r8 = &A[i][0]

    # Compute C[i] pointer: C_base + i * C_stride
    movq    %rdi, %rax
    imulq   %r10, %rax    # rax = i * C_stride
    addq    %r12, %rax    # rax = &C[i][0]
    movq    %rax, %rbx    # rbx = &C[i][0]

    # Middle loop: j from 0 to i
    xorl    %esi, %esi    # j = 0

middle_loop:
    cmpq    %rdi, %rsi
    jg      end_middle    # if j > i, exit

    # Compute A[j] pointer: A_base + j * A_stride
    movq    %rsi, %rax
    imulq   %r11, %rax    # rax = j * A_stride
    addq    %r15, %rax    # rax = &A[j][0]
    movq    %rax, %r9     # r9 = &A[j][0]

    # Compute C[i][j] pointer: &C[i][0] + j * 8
    movq    %rsi, %rax
    salq    $3, %rax      # rax = j * 8
    addq    %rbx, %rax    # rax = &C[i][j]
    movq    %rax, %rcx    # rcx = &C[i][j]

    # Inner loop: compute dot = sum(A[i][k] * A[j][k]) for k = 0..m-1
    # Vectorize in blocks of 4 doubles (AVX 256-bit)

    # Initialize vector accumulator
    vpxor   %ymm2, %ymm2, %ymm2

    # Pointers for inner loop
    movq    %r8, %rdx     # rdx = &A[i][k]
    movq    %r9, %r10     # r10 = &A[j][k]

    # Number of full 4-element blocks
    movq    %r14, %r11
    shrq    $2, %r11      # r11 = m / 4

vec_loop:
    testq   %r11, %r11
    jz      vec_end

    # Load 4 doubles from A[i]
    vmovapd (%rdx), %ymm3
    # Load 4 doubles from A[j]
    vmovapd (%r10), %ymm4
    # Element-wise multiply
    vmulpd  %ymm3, %ymm4, %ymm5
    # Add to accumulator
    vaddpd  %ymm5, %ymm2, %ymm2

    # Advance pointers by 4 doubles (32 bytes)
    addq    $32, %rdx
    addq    $32, %r10
    decq    %r11
    jmp     vec_loop

vec_end:
    # Handle remaining m % 4 elements
    movq    %r14, %r11
    andq    $3, %r11      # r11 = m % 4

    # Initialize scalar tail accumulator
    vxorpd  %xmm6, %xmm6, %xmm6

tail_loop:
    testq   %r11, %r11
    jz      tail_done

    # Load one double from A[i]
    vmovsd  (%rdx), %xmm3
    # Load one double from A[j]
    vmovsd  (%r10), %xmm4
    # Multiply
    vmulsd  %xmm3, %xmm4, %xmm5
    # Add to tail accumulator
    vaddsd  %xmm5, %xmm6, %xmm6

    # Advance pointers by 1 double (8 bytes)
    addq    $8, %rdx
    addq    $8, %r10
    decq    %r11
    jmp     tail_loop

tail_done:
    # Reduce ymm2 to scalar
    # ymm2 = [p0, p1, p2, p3] where p0 is the lowest element
    # Get low 128 bits (elements p0, p1) into xmm3
    # Get high 128 bits (elements p2, p3) into xmm4
    # Fix: vextractf128 requires proper operand sizes and register usage
    # We'll use vmovsd to get the lower 64 bits from the 128-bit halves
    # Actually, let's use a simpler approach with vhaddpd
    
    # First, let's get the low and high 128-bit halves
    # xmm3 = low 128 bits of ymm2 (p0, p1)
    # xmm4 = high 128 bits of ymm2 (p2, p3)
    # The correct syntax for vextractf128 in AT&T syntax is:
    # vextractf128 src2, dst, imm8
    # But we need to be careful about operand size
    
    # Let's use a different approach:
    # Move low 128 bits to xmm3
    vmovdqa  %xmm2, %xmm3    # xmm3 = low 128 bits of ymm2
    
    # Move high 128 bits to xmm4
    # To get the high 128 bits, we can use vextractf128
    # The correct syntax is: vextractf128 %ymm2, %xmm4, $1
    vextractf128 $1, %ymm2, %xmm4
    
    # Add: xmm3 = [p0+p2, p1+p3]
    vaddpd   %xmm4, %xmm3, %xmm3
    # Horizontal add: xmm3[0] = (p0+p2) + (p1+p3) = p0+p1+p2+p3
    vhaddpd  %xmm3, %xmm3, %xmm3
    
    # Add tail sum
    vaddsd   %xmm6, %xmm3, %xmm3
    # Now xmm3[0] = dot product

    # Update C[i][j] = beta * C[i][j] + alpha * dot
    # Load C[i][j]
    vmovsd  (%rcx), %xmm4
    # beta * C[i][j]
    vmulsd  %xmm1, %xmm4, %xmm5
    # alpha * dot
    vmulsd  %xmm0, %xmm3, %xmm3
    # Add
    vaddsd  %xmm5, %xmm3, %xmm3
    # Store
    vmovsd  %xmm3, (%rcx)

    # Next j
    incq    %rsi
    jmp     middle_loop

end_middle:
    # Next i
    incq    %rdi
    jmp     outer_loop

end_outer:
    # Cleanup
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
