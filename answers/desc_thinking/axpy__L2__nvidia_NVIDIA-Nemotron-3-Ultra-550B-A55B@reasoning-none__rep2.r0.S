#include <sys/asm.h>

.text
.global axpy
.type axpy, @function
.align 32

axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # Arguments (System V AMD64 ABI):
    #   rdi = n (long)
    #   rsi = a (double) - passed in xmm0
    #   rdx = x (const double *)
    #   rcx = y (double *)
    #
    # Registers:
    #   ymm0 = broadcasted scalar 'a'
    #   rdx  = pointer to x
    #   rcx  = pointer to y
    #   rdi  = loop counter (n)
    #   rax  = scratch

    # Broadcast scalar 'a' from xmm0 (lower 64 bits) to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    testq %rdi, %rdi
    jle .L_return

    # Align y pointer (rcx) to 32-byte boundary for aligned vector stores
    movq %rcx, %rax
    andq $31, %rax
    jz .L_aligned_start

    # Misaligned: calculate scalar elements to process to align y
    movl $32, %eax
    subq %rax, %rax
    shrq $3, %rax        # rax = (32 - misalignment) / 8  (elements to align)
    cmpq %rdi, %rax
    cmovaq %rdi, %rax    # rax = min(elements_to_align, n)
    testq %rax, %rax
    jz .L_vector_loop

.L_scalar_align:
    vmovsd (%rdx), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rcx), %xmm1, %xmm1
    vmovsd %xmm1, (%rcx)
    addq $8, %rdx
    addq $8, %rcx
    decq %rax
    jnz .L_scalar_align

    subq %rax, %rdi
    jz .L_return

.L_aligned_start:
    # Vector loop: process 4 doubles (32 bytes) per iteration
    # rdi = remaining n (multiple of 4 preferred)
    # Use unrolled loop for better throughput
    movq %rdi, %rax
    andq $3, %rax        # rax = n % 4
    shrq $2, %rdi        # rdi = n / 4 (vector iterations)
    jz .L_tail

.L_vector_loop:
    # Load x (unaligned), compute, store y (aligned)
    vmovupd (%rdx), %ymm1
    vfmadd231pd %ymm0, %ymm1, (%rcx)  # y = a*x + y  (FMA: ymm1 = ymm0*ymm1 + [rcx], store to [rcx])
    # Alternative without FMA (SSE2/AVX compatible):
    # vmovapd (%rcx), %ymm2
    # vmulpd %ymm0, %ymm1, %ymm1
    # vaddpd %ymm2, %ymm1, %ymm1
    # vmovapd %ymm1, (%rcx)
    addq $32, %rdx
    addq $32, %rcx
    decq %rdi
    jnz .L_vector_loop

.L_tail:
    # Process remaining 0-3 elements
    testq %rax, %rax
    jz .L_return

.L_tail_loop:
    vmovsd (%rdx), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rcx), %xmm1, %xmm1
    vmovsd %xmm1, (%rcx)
    addq $8, %rdx
    addq $8, %rcx
    decq %rax
    jnz .L_tail_loop

.L_return:
    vzeroupper
    ret

.size axpy, .-axpy
