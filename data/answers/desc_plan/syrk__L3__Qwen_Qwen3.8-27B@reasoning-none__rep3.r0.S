/* syrk: C = alpha * A * A^T + beta * C (lower triangle only)
 * n x n C, n x m A, row-major
 *
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * System V x86-64 calling convention:
 *   %rdi = n
 *   %rsi = m
 *   %xmm0 = alpha (low double), %xmm1 = alpha (high double) -- actually alpha is in %xmm0
 *   Wait, for double arguments:
 *   %rdi = n
 *   %rsi = m
 *   %xmm0 = alpha
 *   %xmm1 = beta
 *   %rdx = C
 *   %rcx = A
 */

.text
.globl syrk
.type syrk, @function

syrk:
    /* Save callee-saved registers we'll use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* 
     * %rdi = n
     * %rsi = m
     * %xmm0 = alpha
     * %xmm1 = beta
     * %rdx = C
     * %rcx = A
     *
     * Save key values:
     * %r12 = C base
     * %r13 = A base
     * %r14 = n
     * %r15 = m
     */
    movq    %rdx, %r12      /* C base */
    movq    %rcx, %r13      /* A base */
    movq    %rdi, %r14      /* n */
    movq    %rsi, %r15      /* m */

    /* Broadcast alpha and beta to all lanes for vector use */
    movsd   %xmm0, %xmm2    /* alpha in xmm2 */
    movsd   %xmm1, %xmm3    /* beta in xmm3 */
    
    /* Broadcast alpha to all 4 lanes of ymm2, beta to all 4 lanes of ymm3 */
    /* Use vpbroadcastq for scalar double broadcast */
    vpbroadcastq %xmm2, %ymm2   /* ymm2 = alpha in all 4 lanes */
    vpbroadcastq %xmm3, %ymm3   /* ymm3 = beta in all 4 lanes */

    /*
     * Outer loop: i from 0 to n-1
     */
    xorq    %rax, %rax      /* i = 0 */
.Louter_loop:
    cmpq    %rax, %r14
    jge     .Ldone

    /* 
     * Compute base addresses for row i of A and row i of C
     * A_row_i = A + i * m * 8
     * C_row_i = C + i * n * 8
     */
    movq    %r15, %rbx
    imulq   %rax, %rbx      /* rbx = i * m */
    movq    %rbx, %r11
    salq    $3, %r11        /* r11 = i * m * 8 */
    leaq    (%r13, %r11), %r9   /* r9 = A_row_i */

    movq    %r14, %rbx
    imulq   %rax, %rbx      /* rbx = i * n */
    salq    $3, %rbx        /* rbx = i * n * 8 */
    leaq    (%r12, %rbx), %r10  /* r10 = C_row_i */

    /*
     * Middle loop: j from 0 to i
     * For each j, compute dot product of row i and row j of A,
     * then update C[i*n + j] = alpha * dot + beta * C[i*n + j]
     */
    xorq    %r8, %r8        /* j = 0 */
.Lmiddle_loop:
    cmpq    %rax, %r8
    jg      .Lnext_i

    /*
     * Compute dot product of A row i and A row j
     * A_row_j = A + j * m * 8
     */
    movq    %r15, %rbx
    imulq   %r8, %rbx       /* rbx = j * m */
    salq    $3, %rbx        /* rbx = j * m * 8 */
    leaq    (%r13, %rbx), %r11  /* r11 = A_row_j */

    /*
     * Vectorized dot product over k dimension
     * Use AVX with 4 doubles per vector
     * We'll accumulate in ymm4 and ymm5 (two accumulators for unrolling)
     * Actually, let's use a single accumulator ymm4
     */
    vpxor   %ymm4, %ymm4    /* ymm4 = 0 (accumulator) */

    /*
     * Vectorized k loop: process 4 doubles at a time
     * ptr_i = r9, ptr_j = r11, remaining = m
     */
    movq    %r15, %rbx      /* rbx = m (remaining iterations) */
    /* Align pointers? They may not be 32-byte aligned, so use unaligned loads */
    
.Lk_loop:
    cmpq    $3, %rbx
    jl      .Lk_tail
    /* Load 4 doubles from A row i and 4 doubles from A row j */
    vmovupd (%r9), %ymm0    /* 4 doubles from A row i */
    vmovupd (%r11), %ymm1   /* 4 doubles from A row j */
    vmulpd  %ymm0, %ymm1    /* ymm1 = A_i[k..k+3] * A_j[k..k+3] */
    vaddpd  %ymm1, %ymm4    /* ymm4 += ymm1 */
    addq    $32, %r9
    addq    $32, %r11
    subq    $4, %rbx
    jmp     .Lk_loop

.Lk_tail:
    /* Handle remaining 1-3 elements */
    testq   %rbx, %rbx
    je      .Lk_done
    /* Scalar fallback for tail */
    movl    %ebx, %ecx
    xorl    %edx, %edx
.Ltail_scalar:
    cmpq    %rax, %rax      /* dummy, use ecx counter */
    cmpq    $0, %ecx
    jle     .Lk_done
    /* Load scalar double from A row i and A row j */
    movsd   (%r9), %xmm0
    movsd   (%r11), %xmm1
    vmulpd  %xmm0, %xmm1    /* xmm1 = A_i[k] * A_j[k] */
    /* Add to corresponding lane of ymm4 */
    /* Since we don't know which lane, let's just use a scalar accumulator for the tail
       Actually, let me rethink: we can accumulate the tail into a separate scalar 
       and add it after. Or we can use vextract/vinsert. 
       Simpler: accumulate tail elements into ymm0 as scalar in lane 0, then 
       horizontal add at the end. But that's messy.
       
       Let me use a different approach: accumulate everything in scalar for simplicity,
       or use vextractf64/vinsertf64. 
       
       Actually, for correctness and simplicity, let me just do the entire k-loop 
       with scalar if m is small, but that's slow. Let me use a cleaner approach:
       use two scalar accumulators for the tail and add them to ymm4 at the end.
    */
    
    /* For tail, let's just use scalar multiply-add into a temporary, 
       then add to the horizontal sum later. 
       I'll accumulate tail in xmm0 (lane 0 of ymm4 effectively).
       Better: let me just do the tail with scalar and add to the final horizontal sum.
       I'll keep a separate scalar accumulator for the tail.
    */
    
    /* Reset approach: use scalar for tail elements */
    /* I'll store the tail contribution in xmm0 */
    /* Actually, let me just restructure: use scalar loop for everything if simpler,
       but that defeats the purpose. Let me handle tail properly.
       
       For tail elements, I'll multiply and add to the corresponding element of ymm4
       using vextractf64 and vinsertf64.
    */
    
    /* Tail handling: for each remaining element, extract from ymm4, multiply, add, insert back */
    /* This is complex. Let me use a simpler approach: 
       accumulate tail in a separate scalar variable, then add to horizontal sum.
    */
    
    /* Let me restart the tail with a cleaner method: 
       use a scalar accumulator for the tail portion.
    */
    /* I'll use %xmm5 for tail scalar accumulation */
    vpxor   %xmm5, %xmm5    /* tail accumulator = 0 */
    
.Ltail_loop:
    testq   %rbx, %rbx
    je      .Lk_done
    movsd   (%r9), %xmm0
    movsd   (%r11), %xmm1
    vmulpd  %xmm0, %xmm1
    vaddpd  %xmm1, %xmm5    /* accumulate in xmm5 (lane 0) */
    addq    $8, %r9
    addq    $8, %r11
    subq    $1, %rbx
    jmp     .Ltail_loop

.Lk_done:
    /* 
     * Now ymm4 has 4 partial sums from the vectorized part
     * xmm5 has the tail sum (in lane 0, other lanes undefined)
     * We need to combine them and do horizontal sum.
     *
     * First, add the tail contribution to ymm4's lane 0:
     * Actually, let me just do horizontal sum of ymm4 and add the scalar tail.
     *
     * Horizontal sum of ymm4:
     *   vextractf128 to get high 128 bits
     *   vaddpd low and high
     *   vshufpd to pair elements
     *   vaddpd
     *   then extract and add
     */
    
    /* Horizontal sum of ymm4 */
    vextractf128 $1, %ymm4, %xmm0  /* high 128 bits of ymm4 */
    vpermilpd $0x08, %ymm4, %ymm1  /* low 128 bits of ymm4, duplicated? No, let me do it differently */
    
    /* Simpler horizontal sum:
       ymm4 = [a0, a1, a2, a3]
       Step 1: add high half to low half: [a0+a2, a1+a3, ?, ?]
       Step 2: shuffle and add: [a0+a2+a1+a3, ...]
    */
    
    /* Let me use a well-known pattern:
       vextractf128 $1, %ymm4, %xmm0    /* xmm0 = [a2, a3, _, _] */
       vaddpd %xmm0, %ymm4               /* ymm4 = [a0+a2, a1+a3, _, _] */
       vextractf128 $1, %ymm4, %xmm0     /* xmm0 = [_, _, a2, a3] -> no, this doesn't work */
       
       Let me use:
       vextractf128 $1, %ymm4, %xmm0     /* [a2, a3] in low 128 bits */
       vextractf128 $0, %ymm4, %xmm1     /* [a0, a1] in low 128 bits */
       vaddpd %xmm0, %xmm1               /* xmm1 = [a0+a2, a1+a3] */
       vshufpd $0x1, %xmm1, %xmm1        /* [a1+a3, a0+a2] */
       vaddpd %xmm1, %xmm1               /* [a0+a1+a2+a3, a0+a1+a2+a3] */
    */
    
    vextractf128 $1, %ymm4, %xmm0
    vextractf128 $0, %ymm4, %xmm1
    vaddpd    %xmm0, %xmm1
    vshufpd   $0x1, %xmm1, %xmm1
    vaddpd    %xmm1, %xmm1
    /* Now xmm1 lane 0 = a0+a1+a2+a3 */
    
    /* Add the tail contribution from xmm5 */
    /* xmm5 has the tail sum in lane 0 */
    vaddpd    %xmm5, %xmm1
    
    /* Now xmm1 lane 0 = dot product */
    
    /*
     * Compute C[i*n + j] = alpha * dot + beta * C[i*n + j]
     * C_ij is at C_row_i + j * 8 = r10 + j*8
     */
    movq    %r8, %rbx
    salq    $3, %rbx        /* rbx = j * 8 */
    leaq    (%r10, %rbx), %r11  /* r11 = &C[i*n + j] */
    
    /* Load current C value */
    movsd   (%r11), %xmm0   /* xmm0 = C[i*n + j] */
    
    /* Compute alpha * dot + beta * C */
    vmulpd  %xmm1, %xmm2    /* ymm2 = alpha, so xmm2 = alpha * dot (lane 0) */
    vmulpd  %xmm0, %xmm3    /* ymm3 = beta, so xmm3 = beta * C (lane 0) */
    vaddpd  %xmm2, %xmm3    /* xmm3 = alpha * dot + beta * C */
    
    /* Store result */
    movsd   %xmm3, (%r11)
    
    /* Next j */
    incq    %r8
    jmp     .Lmiddle_loop

.Lnext_i:
    /* Next i */
    incq    %rax
    jmp     .Louter_loop

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
