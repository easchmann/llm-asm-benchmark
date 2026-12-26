/*
 * histogram: count occurrences of each value in data array
 * 
 * void histogram(long n, const long *data, long nbins, long *hist)
 * 
 * System V AMD64 calling convention:
 *   RDI = n (number of elements)
 *   RSI = data (input array)
 *   RDX = nbins (number of bins)
 *   RCX = hist (output array)
 */
 
 .text
 .globl histogram
 .type histogram, @function
 .align 32
 
 histogram:
     /* Prologue: save callee-saved registers */
     pushq   %rbx
     pushq   %rbp
     pushq   %r12
     pushq   %r13
     pushq   %r14
     pushq   %r15
 
     /* Move arguments to callee-saved registers */
     movq    %rdi, %r12        /* n */
     movq    %rsi, %r13        /* data */
     movq    %rdx, %r14        /* nbins */
     movq    %rcx, %r15        /* hist */
 
     /* 
      * Initialize histogram to zero
      * Process 4 bins at a time with AVX2
      */
     vxorpd  %ymm0, %ymm0, %ymm0
     movq    %r14, %rax        /* nbins */
     shrq    $2, %rax          /* nbins / 4 */
     testq   %rax, %rax
     jz      .Linit_remainder
 
 .Linit_vector:
     vmovdqu %ymm0, (%r15)
     addq    $32, %r15
     decq    %rax
     jnz     .Linit_vector
 
 .Linit_remainder:
     movq    %r14, %rax
     andq    $3, %rax          /* nbins % 4 */
     testq   %rax, %rax
     jz      .Linit_done
 
 .Linit_scalar:
     movq    $0, (%r15)
     addq    $8, %r15
     decq    %rax
     jnz     .Linit_scalar
 
 .Linit_done:
     /* Restore hist pointer */
     movq    %rcx, %r15
 
     /* 
      * Main counting loop - process 8 elements per iteration
      * using 4 loads + 2x4 gathers/scatters
      */
     movq    %r12, %rax        /* n */
     shrq    $3, %rax          /* n / 8 */
     testq   %rax, %rax
     jz      .Lcount_remainder
 
     /* Broadcast 8 for scaling indices to byte offsets */
     vmovdqa .Lscale8(%rip), %ymm2
 
 .Lcount_vector:
     /* Load 8 indices from data (4 + 4) */
     vmovdqu (%r13), %xmm4     /* load first 4 indices */
     vmovdqu 16(%r13), %xmm5   /* load next 4 indices */
     addq    $64, %r13         /* advance data pointer by 8 elements */
 
     /* Convert indices to byte offsets (multiply by 8) */
     vpmulld %ymm2, %xmm4, %xmm4
     vpmulld %ymm2, %xmm5, %xmm5
 
     /* Gather 4 histogram values for first 4 indices */
     vpgatherdd %xmm4, (%r15), %xmm6
     /* Gather 4 histogram values for next 4 indices */
     vpgatherdd %xmm5, (%r15), %xmm7
 
     /* Increment each by 1 */
     vpaddd  .Lone4(%rip), %xmm6, %xmm6
     vpaddd  .Lone4(%rip), %xmm7, %xmm7
 
     /* Scatter back to histogram */
     vpscatterdd %xmm6, (%r15), %xmm4
     vpscatterdd %xmm7, (%r15), %xmm5
 
     decq    %rax
     jnz     .Lcount_vector
 
 .Lcount_remainder:
     /* Handle remaining elements (n % 8) */
     movq    %r12, %rax
     andq    $7, %rax
     testq   %rax, %rax
     jz      .Ldone
 
     /* Restore data pointer to correct position */
     movq    %rsi, %r13
     movq    %r12, %rdx
     subq    %rax, %rdx        /* n - remainder = processed */
     leaq    (%r13,%rdx,8), %r13  /* data + processed */
 
 .Lcount_scalar:
     movq    (%r13), %rdx      /* load index */
     addq    $8, %r13
     incq    (%r15,%rdx,8)     /* hist[index]++ */
     decq    %rax
     jnz     .Lcount_scalar
 
 .Ldone:
     /* Epilogue: restore callee-saved registers */
     popq    %r15
     popq    %r14
     popq    %r13
     popq    %r12
     popq    %rbp
     popq    %rbx
     retq
 
 .align 32
 .Lscale8:
     .long 8, 8, 8, 8
     .long 8, 8, 8, 8
 .Lone4:
     .long 1, 1, 1, 1
 
 .size histogram, .-histogram
