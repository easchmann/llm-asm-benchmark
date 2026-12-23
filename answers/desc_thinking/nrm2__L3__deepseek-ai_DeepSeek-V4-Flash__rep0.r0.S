    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Arguments: rdi = n, rsi = x
    # Returns: xmm0 = result

    # Save non-volatile registers
    push    %rbx
    push    %r12
    push    %r13

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0 (for 8-element chunks)
    vxorpd  %xmm1, %xmm1, %xmm1    # xmm1 = 0 (for scalar remainder)

    # Handle the bulk (8 elements at a time)
    mov     %rdi, %rax
    and     $7, %eax               # remainder = n % 8
    mov     %rdi, %rcx
    sub     %rax, %rcx             # rcx = n - remainder (multiple of 8)

    # Main loop for 8 elements
    xor     %r8, %r8               # index = 0
    test    %rcx, %rcx
    jz      .Lhandle_remainder

.Lloop8:
    vmovupd (%rsi,%r8,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $8, %r8
    cmp     %rcx, %r8
    jl      .Lloop8

.Lhandle_remainder:
    # Reduce ymm0 to scalar double (horizontal sum)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0    # xmm0 now has sum of 8-element chunks

    # Handle scalar remainder
    test    %rax, %rax
    jz      .Ldone
    mov     %rax, %rcx
    add     %r8, %rcx              # rcx = total elements processed

.Lloop1:
    movsd   (%rsi,%r8,8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    inc     %r8
    cmp     %rcx, %r8
    jl      .Lloop1

.Ldone:
    # Add scalar remainder to chunk sum
    addsd   %xmm1, %xmm0
    # Compute square root
    sqrtsd  %xmm0, %xmm0

    # Restore non-volatile registers
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size nrm2, .-nrm2
