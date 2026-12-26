.section .text
.globl scal
.type scal, @function
scal:
    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double*)

    movq    %rdi, %rcx                # Copy n to rcx for loop counter
    vbroadcastsd %xmm0, %ymm0         # Broadcast scalar 'a' to all 4 lanes of ymm0

    cmpq    $3, %rcx
    jle     .L_scalar_cleanup         # If n <= 3, handle with scalar code

.L_vector_loop:
    vmovupd (%rsi), %ymm1             # Load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1       # Multiply by 'a'
    vmovupd %ymm1, (%rsi)             # Store 4 doubles (unaligned)
    addq    $32, %rsi                 # Advance pointer by 4 * 8 bytes
    subq    $4, %rcx                  # Decrement count by 4
    cmpq    $3, %rcx
    jg      .L_vector_loop            # Continue while count > 3

    # Handle remainder (rcx is 0, 1, 2, or 3)
    testq   %rcx, %rcx
    je      .L_end
    cmpq    $1, %rcx
    je      .L_rem1
    cmpq    $2, %rcx
    je      .L_rem2

.L_rem3:                              # Fallthrough for 3 elements
    vmovsd  16(%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 16(%rsi)
.L_rem2:                              # Fallthrough for 2 elements
    vmovsd  8(%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%rsi)
.L_rem1:                              # Fallthrough for 1 element
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    jmp     .L_end

.L_scalar_cleanup:                    # Scalar loop for n <= 3
    testq   %rcx, %rcx
    je      .L_end
.L_scalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jne     .L_scalar_loop

.L_end:
    vzeroupper                        # Good practice before returning to SSE code
    ret

.size scal, .-scal
