/* axpy.s - AVX2 optimized implementation of axpy (y = a*x + y) */

.text
.align 32
.type axpy, @function
.globl axpy

axpy:
    /* Arguments (System V AMD64 ABI):
     *   rdi = n (long)
     *   xmm0 = a (double)
     *   rsi = x (const double*)
     *   rdx = y (double*)
     */
    
    testq %rdi, %rdi
    jle .L_return

    /* Broadcast scalar 'a' to all lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Check if y is 32-byte aligned */
    movq %rdx, %rax
    andq $31, %rax
    je .L_aligned_start

    /* Misaligned: process scalar elements until y is aligned */
    /* Number of elements to process to align y: (32 - misalignment) / 8 */
    subq %rax, %rdi       /* rdi = n - misalignment_bytes */
    jle .L_scalar_cleanup /* If n <= misalignment_bytes, go to scalar cleanup */

    /* rdi now holds remaining count after alignment loop */
    /* We need to process (32 - rax)/8 elements. 
       Since rax = rdx & 31, (32 - rax)/8 = 4 - rax/8.
       We can use a loop counter. */
    movq %rax, %rcx
    shrq $3, %rcx         /* rcx = misalignment_bytes / 8 = elements to align */
    subq $4, %rcx         /* rcx = elements_to_align - 4 (for loop structure) */
    negq %rcx             /* rcx = 4 - elements_to_align ... this is messy. */

    /* Simpler: just loop until aligned */
.L_align_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    /* Check if y (%rdx) is now aligned */
    testq $31, %rdx
    jnz .L_align_loop

.L_aligned_start:
    /* Main vector loop: process 4 doubles per iteration (256-bit) */
    cmpq $4, %rdi
    jl .L_scalar_cleanup

    /* Use rcx as counter for vector iterations */
    movq %rdi, %rcx
    shrq $2, %rcx          /* rcx = n / 4 */
    jz .L_scalar_cleanup

.L_vector_loop:
    vmovupd (%rsi), %ymm1         /* Load 4 x elements (unaligned) */
    vfmadd231pd (%rdx), %ymm0, %ymm1  /* ymm1 = a*x + y */
    vmovupd %ymm1, (%rdx)         /* Store 4 y elements (unaligned) */
    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jnz .L_vector_loop

    /* Process remaining elements (n % 4) */
    andq $3, %rdi
    jz .L_return

.L_scalar_cleanup:
    /* Scalar epilogue for 1-3 remaining elements */
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    decq %rdi
    jz .L_return
    addq $8, %rsi
    addq $8, %rdx

    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    decq %rdi
    jz .L_return
    addq $8, %rsi
    addq $8, %rdx

    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)

.L_return:
    vzeroupper
    ret

.size axpy, .-axpy
