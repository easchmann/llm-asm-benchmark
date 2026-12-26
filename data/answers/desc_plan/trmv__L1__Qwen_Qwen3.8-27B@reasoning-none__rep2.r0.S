    .text
    .globl trmv
    .p2align 4
trmv:
    # void trmv(long n, const double *L, const double *x, double *y)
    # RDI: n
    # RSI: L
    # RDX: x
    # RCX: y
    
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    
    # Save arguments
    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # L
    movq    %rdx, %r14      # x
    movq    %rcx, %r15      # y
    
    # If n == 0, return (though problem says n >= 1)
    cmpq    $0, %r12
    jle     .Lend
    
    # i = 0
    xorl    %eax, %eax      # i = 0 (use EAX for 32-bit comparison)
    
.Louter:
    # At start of iteration i (in %eax)
    # We need to compute sum_{j=0}^{i} L[i*n+j] * x[j]
    
    # If i == 0, just y[0] = L[0]*x[0]
    cmpl    $0, %eax
    je      .Lscalar_single
    
    # For general i, compute dot product
    # We'll use a simple scalar loop for correctness, with some vectorization
    
    # Actually, let's use the vectorized approach from the plan
    # count = i + 1
    movl    %eax, %ecx
    addl    $1, %ecx        # ecx = i + 1
    
    # Initialize YMM0 to zero
    vxorps  %ymm0, %ymm0, %ymm0
    
    # base_j = i (the current highest j)
    movl    %eax, %edx      # edx = i (base_j)
    
    # Vectorized path: process 8 elements at a time while count >= 8
.Lvec_loop:
    cmpl    $8, %ecx
    jl      .Lscalar_remainder
    
    # We have at least 8 elements from j = base_j-7 to base_j
    # Load 8 L values: L[i*n + (base_j-7)] to L[i*n + base_j]
    # Address: r13 + (i*n + base_j - 7) * 8
    
    # Compute i*n
    movq    %r12, %r8
    imulq   %rax, %r8       # r8 = i * n
    
    # Address for L segment: r13 + (r8 + edx - 7) * 8
    # Let's compute the offset: (i*n + base_j - 7) * 8
    movq    %r8, %r9
    addq    %rdx, %r9       # r9 = i*n + base_j
    subq    $7, %r9         # r9 = i*n + base_j - 7
    salq    $3, %r9         # r9 = (i*n + base_j - 7) * 8
    
    vmovapd (%r13, %r9), %ymm2
    
    # Address for x segment: r14 + (base_j - 7) * 8
    movq    %rdx, %r9
    subq    $7, %r9         # r9 = base_j - 7
    salq    $3, %r9         # r9 = (base_j - 7) * 8
    
    vmovapd (%r14, %r9), %ymm1
    
    # Multiply and accumulate
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    
    # Update: base_j -= 8, count -= 8
    subl    $8, %edx
    subl    $8, %ecx
    
    jmp     .Lvec_loop

.Lscalar_remainder:
    # Handle remaining elements (count < 8)
    # j goes from base_j down to 0
    # base_j is in %edx, count is in %ecx (should equal base_j + 1)
    
    # If count == 0, skip
    testl   %ecx, %ecx
    je      .Lhsum
    
.Lscalar_loop:
    # j = %edx
    # L[i*n + j]
    movq    %r12, %r8
    imulq   %rax, %r8       # r8 = i * n
    
    movq    %r8, %r9
    addq    %rdx, %r9       # r9 = i*n + j
    salq    $3, %r9         # r9 = (i*n + j) * 8
    
    vmovsd  (%r13, %r9), %xmm1
    
    # x[j]
    movq    %rdx, %r9
    salq    $3, %r9         # r9 = j * 8
    
    vmovsd  (%r14, %r9), %xmm2
    
    # Multiply
    vmulsd  %xmm2, %xmm1, %xmm3
    
    # Add to accumulator (use scalar add to low double)
    vaddsd  %xmm3, %xmm0, %xmm0
    
    # Next j
    decl    %edx
    decl    %ecx
    testl   %ecx, %ecx
    jnz     .Lscalar_loop
    
.Lhsum:
    # Horizontal sum of YMM0 (4 doubles)
    # Extract low 128 bits
    vextractf128 $0, %ymm0, %xmm1
    # Extract high 128 bits
    vextractf128 $1, %ymm0, %xmm2
    
    # Add the two 128-bit vectors
    vaddpd  %xmm1, %xmm2, %xmm1
    
    # Now xmm1 has [s0, s1] where s0 = a0+a2, s1 = a1+a3
    # We need s0 + s1
    # Swap the halves: [s1, s0]
    vpermilpd $5, %xmm1, %xmm2
    
    # Add low 64 bits: s0 + s1
    vaddsd  %xmm1, %xmm2, %xmm1
    
    # Store to y[i]
    # Address: r15 + i * 8
    movq    %rax, %r9
    salq    $3, %r9         # r9 = i * 8
    
    vmovsd  %xmm1, (%r15, %r9)
    
    # Next i
    incq    %rax
    cmpq    %rax, %r12
    jl      .Louter
    
    jmp     .Lend

.Lscalar_single:
    # i == 0: y[0] = L[0]*x[0]
    # L[0] is at r13
    vmovsd  (%r13), %xmm1
    vmovsd  (%r14), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15)
    
    # Next i
    incq    %rax
    cmpq    %rax, %r12
    jl      .Louter
    
.Lend:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret
