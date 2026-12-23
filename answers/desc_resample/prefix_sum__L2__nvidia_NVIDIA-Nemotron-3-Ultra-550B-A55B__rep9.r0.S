#include <linux/version.h>
#if LINUX_VERSION_CODE >= KERNEL_VERSION(5,10,0)
/* For newer kernels, .S files might be preprocessed, but we write raw assembly */
#endif

.text
.globl prefix_sum
.type prefix_sum, @function
.align 16
prefix_sum:
    /* Arguments:
     *   rdi = n (count, >= 1)
     *   rsi = a (input array)
     *   rdx = out (output array)
     * Returns: void
     * Clobbers: rax, rcx, rdi, rsi, rdx, ymm0-ymm4
     */

    /* Handle small n (< 4) with scalar code */
    cmp     $4, %rdi
    jl      .L_scalar_entry

    /* Vectorized main loop (AVX2, 4 elements per iteration) */
    vpxor   %ymm2, %ymm2, %ymm2        # ymm2 = carry vector (broadcast 0)
    vpxor   %ymm3, %ymm3, %ymm3        # ymm3 = zero vector
    vmovdqa .Lmask(%rip), %ymm4        # ymm4 = blend mask (high 2 qwords = -1)

.L_vector_loop:
    vmovdqu (%rsi), %ymm0              # Load 4 elements (unaligned)
    add     $32, %rsi                  # Advance input pointer

    /* Inclusive scan within 128-bit lanes (2 elements each) */
    vpalignr $8, %ymm0, %ymm0, %ymm0   # Rotate each lane right by 1 qword: [a0,a1,a2,a3]
    vpsrldq  $8, %ymm0, %ymm1          # Shift each lane right by 1 qword: [0,a0,0,a2]
    vpaddq   %ymm1, %ymm0, %ymm0       # Add: [a0, a0+a1, a2, a2+a3]

    /* Cross-lane fixup: add lane0_sum (index 1) to high lane (indices 2,3) */
    vpermq   $0x55, %ymm0, %ymm1       # Broadcast element 1 (a0+a1) to all lanes
    vblendvpd %ymm3, %ymm1, %ymm1      # Blend with zero using ymm4 mask -> [0, 0, S1, S1]
    vpaddq   %ymm1, %ymm0, %ymm0       # Add: [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    /* Add accumulated carry from previous iterations */
    vpaddq   %ymm2, %ymm0, %ymm0

    /* Store result */
    vmovdqu  %ymm0, (%rdx)             # Store 4 elements (unaligned)
    add      $32, %rdx                 # Advance output pointer

    /* Update carry: broadcast last element (index 3) */
    vpermq   $0xFF, %ymm0, %ymm2       # Broadcast element 3 to all lanes

    sub      $4, %rdi                  # Decrement count by 4
    jnz      .L_vector_loop

    /* Scalar cleanup for remaining 0..3 elements */
.L_scalar_entry:
    test     %rdi, %rdi
    jz       .L_done

    /* Extract scalar carry from vector register (lane 0) */
    vmovq    %xmm2, %rax               # rax = carry

.L_scalar_loop:
    mov      (%rsi), %rcx              # Load next element
    add      %rax, %rcx                # Accumulate
    mov      %rcx, (%rdx)              # Store result
    mov      %rcx, %rax                # Update carry
    add      $8, %rsi
    add      $8, %rdx
    dec      %rdi
    jnz      .L_scalar_loop

.L_done:
    vzeroupper                         # Clean upper YMM state for ABI
    ret

.size prefix_sum, .-prefix_sum

.section .rodata
.align 32
.Lmask:
    .quad 0, 0, -1, -1                 # Mask for vblendvpd: low 2 qwords 0, high 2 qwords -1
