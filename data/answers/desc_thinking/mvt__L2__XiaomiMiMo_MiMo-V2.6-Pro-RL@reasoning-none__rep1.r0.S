    .text
    .globl mvt
    .type mvt, @function
mvt:
    endbr64

    // Argument mapping (System V AMD64 ABI):
    // rdi: n
    // rsi: x1
    // rdx: x2
    // rcx: y_1
    // r8:  y_2
    // r9:  A

    // Preamble
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    // Stack alignment checks (assuming standard prologue from caller pushes retaddr)
    // We pushed 1 (ret) + 1 (rbp) + 5 (regs) = 7 pushes. 
    // Current rsp is 16-byte aligned - 8.
    // To use AVX/SSE without faults, we need 16-byte alignment.
    // Also allocating 8 bytes for temporary y storage (to satisfy user hint, though registers used).
    sub     $8, %rsp        // RSP is now 16-byte aligned.
                            // Space at -8(%rbp) to -16(%rbp) can be used for temporaries.

    // Mark used registers to keep compiler happy if inline, though not applicable here.
    // Manually use them to avoid warnings in some environments if linked as object.
    xor     %eax, %eax

    // Save critical arguments that will be clobbered or need to be preserved across loops
    mov     %rcx, %r12      // r12 = y_1
    mov     %r8,  %r13      // r13 = y_2
    mov     %r9,  %r14      // r14 = A
    mov     %rsi, %r15      // r15 = x1
    mov     %rdx, %r8       // r8  = x2

    cmp     $1, %rdi
    jl      .Lend           // n < 1 (Input precondition says n >= 1, but safe check)

    // Scalar setup
    // For x1 loop:
    // x1[i] += A[i, n-1] * y_1[n-1]
    // This sets up a horizontal accumulation that starts from the last row.
    
    // Find address of A[n-1, 0] = A + (n-1)*n*8
    mov     %rdi, %rax      // rax = n
    imul    %rdi, %rax      // rax = n^2
    lea     -1(%rdi), %rdx  // rdx = n-1
    imul    %rdx, %rax      // rax = n(n-1)
    shl     $3, %rax        // rax = n(n-1)*8
    add     %r14, %rax      // rax = &A[n-1, 0]
    
    // Find address of y_1[n-1]
    dec     %rdx
    lea     (%r12, %rdx, 8), %r10 // r10 = &y_1[n-1]
    
    // Load y_1[n-1] into a vector register for accumulation
    // We will load it into xmm0 (scalar) and multiply with vectors.
    movsd   (%r10), %xmm0   // xmm0 = scalar multiplier
    
    // For x2 loop:
    // x2[i] += A[0, i] * y_2[0] + A[1, i] * y_2[1] + ...
    // We can iterate over rows k=0..n-1.
    // x2 += y_2[k] * A[k, :]
    
    // Let's simply loop over rows k for x2.
    // But we also need to process rows for x1.
    
    // Since x1 update depends on A[i, j]*y_1[j], we can iterate j=0..n-1
    // and do x1 += A[i, j] * y_1[j] for all i.
    // Wait, the previous setup used A[n-1, 0] for x1?
    // Let's use the standard row-major loop structure.
    
    // Strategy:
    // Outer loop over ii (rows of A), blocking not strictly necessary but cache-friendly.
    // Inner loop over j (columns).
    // For each A[i, j]:
    //   x1[i] += A[i,j] * y1[j]
    //   x2[j] += A[i,j] * y2[i]
    
    // Because A is row major, iterating i outer, j inner is good for A[ ].
    // x1[i] is a scalar accumulation (keep in register if possible).
    // x2[j] is scatter (random access). 
    // Since x2 is written to, we can't fully vectorize x2 easily if x2 is the target.
    // However, x1[i] += row_i * y1 is a dot product (vectorizable).
    // x2[j] += A[i,j]*y2[i] means x2 += y2[i] * A[i,:]. This is a vector axpy.
    
    // Optimized approach:
    // 1. Compute x1[i] = x1[i] + dot(A[i,:], y1). 
    //    Loop i=0..n-1. Use 4-way vector dot product.
    // 2. Compute x2[j] = x2[j] + sum_i A[i,j] * y2[i].
    //    This is x2 += A^T y2. 
    //    Iterate i=0..n-1. x2 += A[i,:] * y2[i]. 
    //    This is a vector AXPY.
    
    // We need to traverse A twice, or do it in one pass?
    // One pass A traversal (i outer, j inner) allows:
    //   scalar accumulator for x1[i] (dot product)
    //   vector update for x2 (axpy) -> x2[j] += A[i,j] * y2[i].
    //   This is perfect.
    
    // Algorithm:
    // Loop i = 0 to n-1:
    //   acc = 0 (scalar)
    //   s = y2[i] (scalar)
    //   Loop j = 0 to n-3 (union multiple of 4):
    //     load A_vec (4 doubles)
    //     load y1_vec (4 doubles)
    //     acc += sum(A_vec * y1_vec)
    //     load x2_vec
    //     x2_vec += A_vec * s
    //     store x2_vec
    //   scalar tail for j
    
    xor     %ebx, %ebx      // i = 0
.Louter:
    cmp     %rdi, %rbx
    jge     .LouterEnd
    
    // Compute address of row i of A: A + i*n*8
    mov     %rbx, %rax
    imul    %rdi, %rax
    shl     $3, %rax
    add     %r14, %rax      // rax = pointer to A[i, 0]
    
    // Compute address of x1[i]
    lea     (%r15, %rbx, 8), %r11 // r11 = &x1[i]
    
    // Compute address of y2[i] and broadcast to vector
    movsd   (%r13, %rbx, 8), %xmm7 // xmm7 = y2[i]
    vbroadcastsd %xmm7, %ymm5      // ymm5 = {y2[i], y2[i], ...}
    
    // Initialize accumulator for x1[i]
    vpxor   %ymm6, %ymm6, %ymm6    // ymm6 = 0
    
    mov     %rdi, %rcx
    and     $~3, %rcx               // rcx = n & ~3 (j vector limit)
    
    test    %rcx, %rcx
    jz      .LinnerScalarStart
    
    xor     %edx, %edx              // j = 0
.LinnerVec:
    cmp     %rcx, %rdx
    jge     .LinnerVecEnd
    
    // Load A[i, j:j+3]
    vmovupd (%rax, %rdx, 8), %ymm0
    
    // Load y1[j:j+3]
    vmovupd (%r12, %rdx, 8), %ymm2
    
    // acc += A * y1
    vmulpd  %ymm2, %ymm0, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6
    
    // x2[j:j+3] += A * y2[i]
    vmulpd  %ymm5, %ymm0, %ymm3     // A * y2[i]
    vaddpd  (%r8, %rdx, 8), %ymm3, %ymm3 // + x2
    vmovupd %ymm3, (%r8, %rdx, 8)   // store x2
    
    add     $4, %rdx
    jmp     .LinnerVec
.LinnerVecEnd:
    
.LinnerScalarStart:
    // Reduce ymm6 to scalar
    // ymm6 contains 4 partial sums.
    vextractf128 $1, %ymm6, %xmm0
    vaddpd  %xmm0, %xmm6, %xmm6     // low 2 = sum of high 2 + low 2
    vhaddpd %xmm6, %xmm6, %xmm6     // low 1 = sum(low 2)
    vmovsd  %xmm6, %xmm7            // xmm7[0] = partial dot product
    
    cmp     %rdi, %rdx
    jge     .LinnerScalarEnd
    
.LinnerScalar:
    // Scalar tail
    movsd   (%rax, %rdx, 8), %xmm0  // A[i, j]
    mulsd   (%r12, %rdx, 8), %xmm0  // * y1[j]
    addsd   %xmm0, %xmm7            // acc += ...
    
    vmovsd  (%r8, %rdx, 8), %xmm1   // x2[j]
    vmulsd  %ymm5, %ymm0, %ymm2    // Wait, y2[i] is in ymm5[0] (which is xmm7 alias?)
    // Correction: xmm7 was overwritten by dots.
    // Reload y2[i] or keep in scalar register?
    // Let's use xmm8 for y2[i].
    vmovsd  (%r13, %rbx, 8), %xmm8  // y2[i]
    mulsd   %xmm0, %xmm8            // y2[i] * A[i, j]  -- Wait, xmm0 modified above.
    
    // Let's rewrite scalar tail carefully.
    // Load A
    vmovsd  (%rax, %rdx, 8), %xmm0  // A[i, j]
    // Update x2
    vmovsd  (%r13, %rbx, 8), %xmm8  // y2[i]
    mulsd   %xmm0, %xmm8            // p = y2[i] * A[i, j]
    addsd   (%r8, %rdx, 8), %xmm8   // p += x2[j]
    vmovsd  %xmm8, (%r8, %rdx, 8)   // x2[j] = p
    
    // Update dot
    mulsd   (%r12, %rdx, 8), %xmm0  // A[i, j] * y1[j]
    addsd   %xmm0, %xmm7            // acc += ...
    
    inc     %rdx
    cmp     %rdi, %rdx
    jl      .LinnerScalar
.LinnerScalarEnd:
    
    // Add accumulator to x1[i]
    addsd   (%r11), %xmm7
    vmovsd  %xmm7, (%r11)
    
    inc     %rbx
    jmp     .Louter
.LouterEnd:
    
    // Epilogue
    vzeroupper
    
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

