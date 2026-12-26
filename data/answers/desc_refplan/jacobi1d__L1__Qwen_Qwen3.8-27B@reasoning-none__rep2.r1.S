    .file   "jacobi1d.S"
    .globl  jacobi1d
    .type   jacobi1d, @function

    .text

    .section .rodata
    .align 32
.L3.0:
    .quad   0x4008000000000000
    .quad   0x4008000000000000
    .quad   0x4008000000000000
    .quad   0x4008000000000000

    .text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to half-steps: 2 * tsteps
    shl     $1, %rdi          # rdi = 2 * tsteps

    # r9 = n - 1 (end of interior, exclusive bound for scalar loop)
    mov     %rsi, %r9
    dec     %r9               # r9 = n - 1

    # Compute vector end: r8 = 1 + ((n - 2) & -4)
    mov     %rsi, %r8
    dec     %r8               # r8 = n - 1
    dec     %r8               # r8 = n - 2
    and     $-4, %r8          # r8 = (n - 2) & -4
    inc     %r8               # r8 = 1 + ((n - 2) & -4)

    # Load 3.0 broadcast into ymm2
    movl    $.L3.0, %r11
    vbroadcastsd  (%r11), %ymm2

    # Also load scalar 3.0 into xmm2 for scalar division
    # The lower 64 bits of the broadcast value is 3.0
    # We can just load it directly
    movl    $.L3.0, %r11
    movsd   (%r11), %xmm2     # xmm2 = 3.0 (lower 64 bits)

    # Main loop over half-steps
.Lhalf_loop:
    test    %rdi, %rdi
    jle     .Ldone

    # Vector part: i from 1 while i < r8, step 4
    mov     $1, %rax
    cmp     %r8, %rax
    jge     .Lvec_done

.Lvec_loop:
    # src = rdx, dst = rcx
    # For index i (rax):
    #   load src[i-1..i+2] from rdx + 8*(i-1)
    #   load src[i..i+3]   from rdx + 8*i
    #   load src[i+1..i+4] from rdx + 8*(i+1)

    mov     %rax, %r10
    shl     $3, %r10          # r10 = 8 * i

    # addr1 = rdx + 8*(i-1) = rdx + r10 - 8
    lea     -8(%rdx, %r10, 1), %r11
    vmovupd (%r11), %ymm0     # src[i-1..i+2]

    # addr2 = rdx + 8*i
    vmovupd (%rdx, %r10, 1), %ymm1  # src[i..i+3]

    # addr3 = rdx + 8*(i+1) = rdx + r10 + 8
    lea     8(%rdx, %r10, 1), %r11
    vmovupd (%r11), %ymm3     # src[i+1..i+4]

    # Sum: ymm0 + ymm1 + ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Divide by 3.0
    vdivpd  %ymm2, %ymm0, %ymm0

    # Store to dst[i..i+3] = rcx + 8*i
    vmovupd %ymm0, (%rcx, %r10, 1)

    # Increment i by 4
    add     $4, %rax
    cmp     %r8, %rax
    jl      .Lvec_loop

.Lvec_done:
    # Scalar part: i from rax while i < n-1 (r9)
    # rax is already at the correct starting point (either 1 if no vector iterations,
    # or r8 if vector loop ran)
    cmp     %r9, %rax
    jge     .Lscalar_done

.Lscalar_loop:
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    mov     %rax, %r10
    shl     $3, %r10          # r10 = 8*i

    # src[i-1]
    lea     -8(%rdx, %r10, 1), %r11
    movsd   (%r11), %xmm0

    # src[i]
    movsd   (%rdx, %r10, 1), %xmm1

    # src[i+1]
    lea     8(%rdx, %r10, 1), %r11
    movsd   (%r11), %xmm3

    # Sum: xmm0 + xmm1 + xmm3
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0

    # Divide by 3.0
    divsd   %xmm2, %xmm0

    # Store to dst[i]
    movsd   %xmm0, (%rcx, %r10, 1)

    inc     %rax
    cmp     %r9, %rax
    jl      .Lscalar_loop

.Lscalar_done:
    # Swap src and dst
    xchg    %rdx, %rcx

    # Decrement half-step counter
    dec     %rdi
    jmp     .Lhalf_loop

.Ldone:
    # After even number of half-steps, pointers are back to original A and B
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
