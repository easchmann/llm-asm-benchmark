    .text
    .globl trmv
    .p2align 4
trmv:
    # void trmv(long n, const double *L, const double *x, double *y)
    # RDI: n
    # RSI: L (base pointer to n x n row-major matrix)
    # RDX: x (base pointer to n doubles)
    # RCX: y (base pointer to n doubles)
    
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Load arguments
    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # L
    movq    %rdx, %r14      # x
    movq    %rcx, %r15      # y
    
    # If n <= 0, return (though problem says n >= 1)
    cmpq    $0, %r12
    jle     .Lend
    
    # i = 0
    xorl    %eax, %eax      # i = 0
    
.Louter:
    # At start of iteration i (in %rax)
    # Compute sum_{j=0}^{i} L[i*n + j] * x[j]
    
    # Initialize YMM0 to zero
    vxorps  %ymm0, %ymm0, %ymm0
    
    # j goes from 0 to i
    xorl    %ecx, %ecx      # j = 0
    
    # Precompute row base: L + i*n
    movq    %rax, %rdx      # rdX = i
    movq    %r12, %rbx      # rbX = n
    imulq   %rbx, %rdx      # rdX = i * n
    
    # Address of L[i][j] for j=0: L + i*n*8
    leaq    (%r13, %rdx, 8), %r8   # r8 = &L[i][0]
    
    # Address of x[0]: x
    movq    %r14, %r9       # r9 = &x[0]
    
    # count = i + 1
    movq    %rax, %r10
    addq    $1, %r10        # r10 = i + 1
    
    # Vectorized path: process 8 elements at a time while count >= 8
    # j is in %ecx, we process j to j+7
.Lvec_loop:
    cmpq    $8, %r10
    jl      .Lscalar_remainder
    
    # We have at least 8 elements from j to j+7
    # L[i][j] to L[i][j+7] are at r8 + j*8 to r8 + (j+7)*8
    # x[j] to x[j+7] are at r9 + j*8 to r9 + (j+7)*8
    
    # Load 8 L values
    vmovapd (%r8, %rcx, 8), %ymm1
    
    # Load 8 x values
    vmovapd (%r9, %rcx, 8), %ymm2
    
    # Multiply and accumulate
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    
    # Update
    addq    $8, %rcx
    subq    $8, %r10
    
    jmp     .Lvec_loop

.Lscalar_remainder:
    # Handle remaining elements (count < 8)
    # j is in %ecx, count is in %r10
    # Process each remaining element
    
.Lscalar_loop:
    testq   %r10, %r10
    je      .Lhsum
    
    # L[i][j] at r8 + j*8
    vmovsd  (%r8, %rcx, 8), %xmm1
    
    # x[j] at r9 + j*8
    vmovsd  (%r9, %rcx, 8), %xmm2
    
    # Multiply and add to accumulator
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    
    addq    $1, %rcx
    decq    %r10
    jmp     .Lscalar_loop

.Lhsum:
    # Horizontal sum of YMM0 (4 doubles)
    # Extract low 128 bits
    vextractf128 $0, %ymm0, %xmm1
    # Extract high 128 bits
    vextractf128 $1, %ymm0, %xmm2
    
    # Add the two 128-bit vectors: [a0, a1] + [a2, a3] = [a0+a2, a1+a3]
    vaddpd  %xmm1, %xmm2, %xmm1
    
    # Now xmm1 has [s0, s1] where s0 = a0+a2, s1 = a1+a3
    # We need s0 + s1
    # Shuffle to get [s1, s0]
    vshufpd $5, %xmm1, %xmm1, %xmm2
    
    # Add low 64 bits: s0 + s1
    vaddsd  %xmm1, %xmm2, %xmm1
    
    # Store to y[i]
    # y[i] is at r15 + i*8
    movq    %rax, %r10
    salq    $3, %r10
    vmovsd  %xmm1, (%r15, %r10)
    
    # Next i
    incq    %rax
    cmpq    %rax, %r12
    jl      .Louter
    
.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
