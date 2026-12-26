    .file   "nrm2.S"
    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # Prologue
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    # Save arguments
    mov     %rdi, %r13          # r13 = n (remaining element count)
    mov     %rsi, %r12          # r12 = x (current pointer)

    # Initialize accumulators
    vpxor   %xmm0, %xmm0, %xmm0   # xmm0 = 0.0 (scalar accumulator)
    vpxor   %ymm1, %ymm1, %ymm1   # ymm1 = 0.0 (vector accumulator)

    # -------------------------------------------------------
    # Phase 1: Handle misalignment with scalar code
    # -------------------------------------------------------
    # Check if x is 32-byte aligned
    mov     %r12, %r14
    and     $31, %r14             # r14 = x & 31

    test    %r14, %r14
    je      .L_aligned

    # Compute elements to process for alignment
    mov     $32, %r14
    sub     %r12, %r14            # r14 = 32 - (x % 32)
    shr     $3, %r14              # r14 = (32 - x%32) / 8

    # If n < r14, do all scalar
    cmp     %r14, %r13
    jb      .L_all_scalar

    # Process r14 elements to align
.L_align_loop:
    movsd   (%r12), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    add     $8, %r12
    dec     %r14
    jnz     .L_align_loop

.L_aligned:
    # -------------------------------------------------------
    # Phase 2: AVX main loop
    # -------------------------------------------------------
    cmp     $4, %r13
    jb      .L_scalar_remainder

.L_avx_loop:
    vmovapd (%r12), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    add     $32, %r12
    sub     $4, %r13
    cmp     $4, %r13
    jae     .L_avx_loop

    # -------------------------------------------------------
    # Phase 3: Scalar remainder
    # -------------------------------------------------------
.L_scalar_remainder:
    test    %r13, %r13
    je      .L_reduce

.L_scalar_loop:
    movsd   (%r12), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    add     $8, %r12
    dec     %r13
    jnz     .L_scalar_loop

    # -------------------------------------------------------
    # Phase 4: Reduce and combine
    # -------------------------------------------------------
.L_reduce:
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = [s2, s3]
    vhaddpd  %xmm2, %xmm1, %xmm1    # xmm1 = [s0+s1, s2+s3]
    movhlps  %xmm1, %xmm2           # xmm2 = s2+s3
    addsd    %xmm2, %xmm1           # xmm1 = s0+s1+s2+s3
    addsd    %xmm1, %xmm0           # xmm0 = total sum
    sqrtsd   %xmm0, %xmm0           # xmm0 = sqrt(total)

    # Epilogue
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    # -------------------------------------------------------
    # All-scalar path
    # -------------------------------------------------------
.L_all_scalar:
.L_all_scalar_loop:
    movsd   (%r12), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    add     $8, %r12
    dec     %r13
    jnz     .L_all_scalar_loop
    jmp     .L_reduce

    .size nrm2, .-nrm2
