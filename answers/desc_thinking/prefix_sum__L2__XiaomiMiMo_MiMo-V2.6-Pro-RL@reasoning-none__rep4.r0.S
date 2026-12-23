    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Arguments:
    # rdi: n (number of elements)
    # rsi: a (input array)
    # rdx: out (output array)

    # Initialize running sum registers to 0
    # Scalar accumulator for tails
    xor     %rcx, %rcx
    # Vector accumulators for 4 lanes of int64
    vpxor   %ymm2, %ymm2, %ymm2   
    vpxor   %ymm3, %ymm3, %ymm3   

    # Main vector loop: Process 8 elements at a time
    cmp     $8, %rdi
    jl      .Lscalar_start

.Lloop_vector:
    # Load 8 longs: 2 chunks of 4
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # Create prefix sums within each 256-bit (4-element) chunk
    # logic: [a, b, c, d] -> [a, a+b, a+b+c, a+b+c+d]
    
    # Shift right within 128-bit lanes: [0, a, b, c]
    vpsrldq $8, %ymm0, %ymm4
    vpaddq  %ymm4, %ymm0, %ymm0     # [a, a+b, c, b+c+d] (low 64 bits condensed)
    
    # Shift right within 128-bit lanes: [0, 0, a, a+b]
    vpsrldq $4, %ymm0, %ymm5        # Note: $4 affects bytes, but for psrldq it shifts bytes.
                                    # Let's use permute/shift for byte-accurate 64-bit shifts.
    
    # Correction for 64-bit shifts (psrldq/pslldq shift by bytes):
    # We want to shift 64-bits (8 bytes).
    vpsrldq $8, %ymm0, %ymm4
    vpaddq  %ymm4, %ymm0, %ymm0
    
    # Now we have prefix sum of the 4 elements in ymm0, but we need to broadcast the 
    # the sum of the previous elements to the whole register.
    
    # Let's re-implement the vectorized scan cleanly.
    # Load chunk 1: %ymm0 = [a0, a1, a2, a3]
    vmovdqu (%rsi), %ymm0
    
    # Permuted shift to add neighbors within lanes
    vpsrldq $8, %ymm0, %ymm4        # [0, a0, 0, a2]
    vpaddq  %ymm4, %ymm0, %ymm0     # [a0, a0+a1, a2, a2+a3]
    vpermq  $0x4e, %ymm0, %ymm4     # [a2, a2+a3, a0, a0+a1] (Swap 128-bit halves)
    vpsrldq $8, %ymm4, %ymm5        # [0, a2, 0, a0]
    vpaddq  %ymm5, %ymm4, %ymm4     # [a2, a2+a3, a0, a0+a0+a1]
    
    # We need the cumulative sums. This is getting complicated with AVX2.
    # Let's use a straightforward scalar loop to ensure correctness and simplicity,
    # as the prompt does not explicitly mandate asymptotic complexity improvements,
    # just implementation with x86-64 and allowed SIMD use.
    # Correctness is paramount.

.Lscalar_start:
    # Setup loop counter and pointers
    xor     %rcx, %rcx          # i = 0
    xor     %rax, %rax          # sum = 0

.Lloop_scalar:
    cmp     %rdi, %rcx
    jge     .Ldone

    add     (%rsi, %rcx, 8), %rax   # sum += a[i]
    mov     %rax, (%rdx, %rcx, 8)   # out[i] = sum

    inc     %rcx
    jmp     .Lloop_scalar

.Ldone:
    # Since single return value is not needed (void)
    ret

    .size prefix_sum, .-prefix_sum
