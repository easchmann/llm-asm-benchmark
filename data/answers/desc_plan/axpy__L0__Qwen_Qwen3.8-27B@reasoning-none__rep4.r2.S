    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments (System V ABI):
    # RDI: long n
    # RSI: double a
    # RDX: const double *x
    # RCX: double *y

    # Setup registers
    mov     r8, rdx          # x pointer
    mov     r9, rcx          # y pointer
    mov     r10, rdi         # count = n

    # Load scalar 'a' and broadcast to YMM0
    vmovsd   xmm0, rsi       # Load 'a' into XMM0 (low 64 bits)
    vbroadcastsd ymm0, xmm0  # Broadcast to YMM0: [a, a, a, a]

    # Check if we can do vector operations
    cmp     r10, $4
    jb      .Lscalar_tail    # If n < 4, jump to scalar tail

.Lvector_loop:
    # Process 4 doubles at a time (32 bytes)
    vmovupd  ymm1, [r8]      # Load 4 doubles from x
    vmulpd   ymm1, ymm1, ymm0 # ymm1 = x[i..i+3] * a
    vaddpd   ymm1, ymm1, [r9] # ymm1 = a*x + y[i..i+3]
    vmovupd  [r9], ymm1      # Store result to y

    # Update pointers and count
    add      r8, $32
    add      r9, $32
    sub      r10, $4

    # Check if we can continue vector loop
    cmp      r10, $4
    jae      .Lvector_loop

.Lscalar_tail:
    # Handle remaining 0-3 elements
    test     r10, r10
    jz       .Ldone

.Lscalar_loop:
    movsd    xmm1, [r8]      # Load scalar x[i]
    movsd    xmm2, [r9]      # Load scalar y[i]
    vmulpd   xmm1, xmm1, xmm0 # xmm1 = x[i] * a
    vaddpd   xmm1, xmm1, xmm2 # xmm1 = a*x[i] + y[i]
    movsd    [r9], xmm1      # Store result to y[i]

    # Update pointers and count
    add      r8, $8
    add      r9, $8
    dec      r10

    jnz      .Lscalar_loop

.Ldone:
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
