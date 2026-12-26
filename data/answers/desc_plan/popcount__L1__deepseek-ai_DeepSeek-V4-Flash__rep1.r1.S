    .text
    .globl popcount

popcount:
    # Save callee-saved registers we use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = a, rdx = counts
    movq    %rdi, %rcx          # use rcx as vector loop index (i)

    # Check if n >= 4 to use vector path
    cmpq    $4, %rdi
    jl      .Lscalar_only

    # ---- setup for vector loop ----
    # r8 = pointer to current a element
    # r9 = pointer to current counts element
    movq    %rsi, %r8
    movq    %rdx, %r9

    # Build the 16-byte LUT in xmm0:
    # LUT[0..15] = popcount of nibble value (0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4)
    movq    $0x0302030201020100, %rax
    movq    %rax, %xmm0
    movq    $0x0403030302030203, %rax
    movq    %rax, %xmm1
    punpcklqdq %xmm1, %xmm0    # xmm0 = LUT bytes
    vinserti128 $1, %xmm0, %ymm0, %ymm0   # duplicate to both 128-bit lanes

    # Loop condition: i + 4 <= n  =>  i <= n-4
    leaq    -4(%rdi), %r11     # r11 = n-4
    xorl    %ecx, %ecx         # i = 0

.Lvector_loop:
    cmpq    %rcx, %r11
    jl      .Lvector_done

    # Load 4 elements (32 bytes) from a
    vmovdqu (%r8), %ymm1

    # Extract low nibble: and with 0x0f
    vpand   .Lnibble_mask(%rip), %ymm1, %ymm2

    # Extract high nibble: shift right 4 then and with 0x0f
    vpsrlq  $4, %ymm1, %ymm3
    vpand   .Lnibble_mask(%rip), %ymm3, %ymm3

    # Popcount per nibble via LUT
    vpshufb %ymm2, %ymm0, %ymm2
    vpshufb %ymm3, %ymm0, %ymm3
    vpaddb  %ymm2, %ymm3, %ymm1   # byte popcounts (each 0..8)

    # Sum each 8-byte lane to 64-bit values
    # vpsadbw operates on the byte structure: for each 128-bit lane, it produces two 64-bit sums
    # We need 4 64-bit sums total. We'll do:
    #   ymm1 = [b0..b31]  (8 bytes per 64-bit word)
    #   vpsadbw with zero: sums bytes within each 64-bit chunk
    vpxor   %ymm4, %ymm4, %ymm4
    vpsadbw %ymm1, %ymm4, %ymm1   # ymm1 = [s0,s1,s2,s3] each 64-bit

    # Store 4 results
    vmovdqu %ymm1, (%r9)

    # Increment pointers and index
    addq    $32, %r8
    addq    $32, %r9
    addq    $4, %rcx
    jmp     .Lvector_loop

.Lvector_done:
    # rcx now holds the number of elements processed (multiple of 4)
    # Remaining = n - rcx
    movq    %rdi, %r10
    subq    %rcx, %r10          # remaining count
    je      .Ldone              # if zero, nothing left

    # Set pointers to start of remaining elements
    leaq    (%rsi,%rcx,8), %r8
    leaq    (%rdx,%rcx,8), %r9
    jmp     .Lscalar_loop

.Lscalar_only:
    # No vector path, simply process all elements scalar
    movq    %rdi, %r10          # remaining = n
    movq    %rsi, %r8
    movq    %rdx, %r9

.Lscalar_loop:
    testq   %r10, %r10
    jle     .Ldone

    movq    (%r8), %rax
    popcnt  %rax, %rax
    movq    %rax, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jmp     .Lscalar_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
    .align 32
.Lnibble_mask:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
