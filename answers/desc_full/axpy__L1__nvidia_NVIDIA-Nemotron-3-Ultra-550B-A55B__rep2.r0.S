.section .text
.globl axpy
.type axpy, @function
axpy:
    # Broadcast scalar 'a' (in xmm0) to all 4 lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # Check if n <= 3, if so skip vector loop
    cmpq    $3, %rdi
    jle     .Lscalar

.Lvector:
    # Load 4 doubles from x (rdx) and y (rcx)
    vmovupd (%rdx), %ymm1
    vmovupd (%rcx), %ymm2

    # Compute a * x + y
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = a * x
    vaddpd  %ymm2, %ymm1, %ymm1   # ymm1 = a*x + y

    # Store result to y
    vmovupd %ymm1, (%rcx)

    # Advance pointers by 4 elements (32 bytes)
    addq    $32, %rdx
    addq    $32, %rcx

    # Decrement count by 4
    subq    $4, %rdi
    jg      .Lvector                # Continue while n > 0 (i.e. at least 4 left)

.Lscalar:
    # Handle remainder (0 to 3 elements)
    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rdx), %xmm1           # Load x[i]
    mulsd   %xmm0, %xmm1            # xmm1 = a * x[i]
    addsd   (%rcx), %xmm1           # xmm1 += y[i]
    movsd   %xmm1, (%rcx)           # Store y[i]

    addq    $8, %rdx
    addq    $8, %rcx
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    ret
.size axpy, .-axpy
