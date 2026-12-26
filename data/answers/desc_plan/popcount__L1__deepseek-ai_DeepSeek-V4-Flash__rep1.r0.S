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
    xorl    %eax, %eax          # not used, but keep clean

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
    # We'll create it once and replicate to both lanes
    movq    $0x0302030201020100, %rax
    movq    %rax, %xmm0
    movq    $0x0403030302030203, %rax
    movq    %rax, %xmm1
    punpcklqdq %xmm1, %xmm0    # now xmm0 = [0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4] as bytes
    vinserti128 $1, %xmm0, %ymm0, %ymm0   # duplicate LUT to both 128-bit lanes

    # Loop condition: i + 4 <= n  =>  i <= n-4
    leaq    -4(%rdi), %r11     # r11 = n-4
    xorl    %ecx, %ecx         # i = 0

.Lvector_loop:
    cmpq    %rcx, %r11
    jl      .Lvector_done

    # Load 4 elements (32 bytes) from a
    vmovdqu (%r8), %ymm1

    # Compute popcount for each byte via LUT
    # Split bytes into low and high nibble:
    vpand   .Lnibble_mask(%rip), %ymm1, %ymm2   # low nibble
    vpsrlw  $4, %ymm1, %ymm3
    vpand   .Lnibble_mask(%rip), %ymm3, %ymm3   # high nibble

    # Use vpshufb with LUT
    vpshufb %ymm2, %ymm0, %ymm2
    vpshufb %ymm3, %ymm0, %ymm3
    vpaddb  %ymm2, %ymm3, %ymm1   # byte popcounts (0..8)

    # Now sum each 8-byte lane into a 64-bit count
    vpsadbw %ymm1, %ymm0, %ymm1   # lane sums → ymm1 = [count0, count1, count2, count3] each 64-bit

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
