.globl axpy
axpy:
    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (const double*)
    #   rdx = y (double*)

    # Broadcast scalar a into ymm1 (all 4 lanes)
    vbroadcastsd ymm1, xmm0

    # Compute number of elements for vector loop: r10 = n & ~3
    mov %rdi, %r10
    and $-4, %r10          # r10 = floor(n/4)*4

    # Initialize loop counter
    xor %r8, %r8           # i = 0

    # Check if vector loop should run (n >= 4)
    cmp $4, %rdi
    jl .Ltail              # if n < 4, go directly to tail

.Lvector_loop:
    # Loop while i < r10
    cmp %r10, %r8
    jge .Ltail_done

    # Load 4 doubles from x[i]
    vmovupd (%rsi, %r8, 8), %ymm2

    # Load 4 doubles from y[i]
    vmovupd (%rdx, %r8, 8), %ymm3

    # Compute ymm3 = a * x[i] + y[i] using FMA
    vfmadd231pd %ymm2, %ymm1, %ymm3   # ymm3 = ymm1*ymm2 + ymm3

    # Store result back to y[i]
    vmovupd %ymm3, (%rdx, %r8, 8)

    # Increment loop counter by 4
    add $4, %r8
    jmp .Lvector_loop

.Ltail_done:
    # At this point, r8 == r10 (multiple of 4)
    # Remaining elements = n - r8
    jmp .Ltail_check

.Ltail:
    # Set r8 = 0 (if we jumped here directly)
    xor %r8, %r8

.Ltail_check:
    # Check if all elements processed
    cmp %rdi, %r8
    jge .Ldone

.Ltail_loop:
    # Process one element at a time
    # Load x[i]
    movsd (%rsi, %r8, 8), %xmm2

    # Load y[i]
    movsd (%rdx, %r8, 8), %xmm3

    # Compute xmm2 = a * x[i] + y[i]
    mulsd %xmm0, %xmm2    # xmm2 = a * x[i]
    addsd %xmm3, %xmm2    # xmm2 = a*x[i] + y[i]

    # Store result
    movsd %xmm2, (%rdx, %r8, 8)

    # Increment counter
    inc %r8
    cmp %rdi, %r8
    jl .Ltail_loop

.Ldone:
    # Restore ymm registers? Not needed for correctness; caller will not rely on them.
    vzeroupper            # Clear upper bits of ymm registers for SSE compatibility
    ret
