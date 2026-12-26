/* histogram.S - AVX2 optimized histogram implementation */

.section .text
.global histogram
.type histogram, @function
.align 16

histogram:
    /* Function prologue */
    pushq %rbp
    movq %rsp, %rbp
    
    /* 
     * Registers:
     * rdi = n (number of elements)
     * rsi = data (input array)
     * rdx = nbins (number of bins)
     * rcx = hist (output array)
     */
    
    /* Save callee-saved registers we'll use */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* Move arguments to callee-saved registers */
    movq %rdi, %r12          /* n */
    movq %rsi, %r13          /* data */
    movq %rdx, %r14          /* nbins */
    movq %rcx, %r15          /* hist */
    
    /* Initialize hist array to zeros */
    /* We'll do this in chunks of 32 bytes (4 longs) using AVX2 */
    testq %r14, %r14
    jz .Ldone_init
    
    vxorps %ymm0, %ymm0, %ymm0  /* Zero vector */
    movq %r14, %rax
    shrq $2, %rax               /* nbins / 4 */
    testq %rax, %rax
    jz .Linit_remainder
    
.Linit_vector:
    vmovdqu %ymm0, (%r15)
    addq $32, %r15
    decq %rax
    jnz .Linit_vector
    
.Linit_remainder:
    /* Handle remaining bins (nbins % 4) */
    movq %r14, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .Linit_done
    
.Linit_scalar:
    movq $0, (%r15)
    addq $8, %r15
    decq %rax
    jnz .Linit_scalar
    
.Linit_done:
    /* Restore hist pointer */
    movq %rcx, %r15
    
.Ldone_init:
    /* Main histogram computation */
    /* Process 8 elements at a time using AVX2 gather (if available) or scalar fallback */
    /* Since AVX2 doesn't have efficient gather for 64-bit indices, we'll use a hybrid approach:
     * - Process data in chunks
     * - Use scalar loads but vectorized bin updates where possible
     * - Actually, for histogram with scattered writes, scalar is often best
     * - But we can process multiple independent histograms or use sorting
     * - Simpler: scalar loop with loop unrolling and prefetching
     */
    
    movq %r12, %rax          /* n */
    testq %rax, %rax
    jz .Lcompute_done
    
    /* Prefetch first cache line of data */
    prefetcht0 (%r13)
    
    /* Unroll by 8 */
    movq %rax, %rbx
    shrq $3, %rbx            /* n / 8 */
    testq %rbx, %rbx
    jz .Lcompute_remainder
    
.Lcompute_loop8:
    /* Prefetch next cache line */
    prefetcht0 64(%r13)
    
    /* Load 8 data elements */
    movq (%r13), %rdi
    movq 8(%r13), %rsi
    movq 16(%r13), %rdx
    movq 24(%r13), %rcx
    movq 32(%r13), %r8
    movq 40(%r13), %r9
    movq 48(%r13), %r10
    movq 56(%r13), %r11
    
    /* Increment corresponding histogram bins */
    incq (%r15,%rdi,8)
    incq (%r15,%rsi,8)
    incq (%r15,%rdx,8)
    incq (%r15,%rcx,8)
    incq (%r15,%r8,8)
    incq (%r15,%r9,8)
    incq (%r15,%r10,8)
    incq (%r15,%r11,8)
    
    addq $64, %r13
    decq %rbx
    jnz .Lcompute_loop8
    
.Lcompute_remainder:
    /* Handle remaining elements (n % 8) */
    movq %r12, %rax
    andq $7, %rax
    testq %rax, %rax
    jz .Lcompute_done
    
.Lcompute_scalar:
    movq (%r13), %rdi
    incq (%r15,%rdi,8)
    addq $8, %r13
    decq %rax
    jnz .Lcompute_scalar
    
.Lcompute_done:
    /* Restore registers and return */
    vzeroupper
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    popq %rbp
    ret

.size histogram, .-histogram
