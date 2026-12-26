    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    # Initialize histogram bins to zero
    xor eax, eax
.Lzero_loop:
    cmp rax, rdx
    jge .Lzero_done
    movq $0, (rcx, rax, 8)
    inc rax
    jmp .Lzero_loop
.Lzero_done:

    # Process data in chunks of 8 (AVX2) or scalar remainder
    xor r8, r8                # index i = 0
    mov r9, rdi               # n
    # Handle vector loop only if n >= 16 (at least two 8-wide iterations)
    cmp r9, 16
    jl .Lscalar_loop

    # Vectorized loop with AVX2
.Lvector_loop:
    # process 8 elements at a time
    vmovdqu ymm0, (rsi, r8, 8)     # load 8 longs

    # Need to handle each lane separately (AVX2 has no scatter for 64-bit)
    # So extract each 64-bit element and increment hist[b]
    vpextrq r10, xmm0, 0
    incq (rcx, r10, 8)
    vpextrq r10, xmm0, 1
    incq (rcx, r10, 8)
    vpermq ymm1, ymm0, 0x4E       # swap high and low 128-bit lanes
    vpextrq r10, xmm1, 0
    incq (rcx, r10, 8)
    vpextrq r10, xmm1, 1
    incq (rcx, r10, 8)

    vpermq ymm2, ymm0, 0xB1       # rotate lanes: [2,3,0,1]
    vpextrq r10, xmm2, 0
    incq (rcx, r10, 8)
    vpextrq r10, xmm2, 1
    incq (rcx, r10, 8)
    vpermq ymm3, ymm0, 0x1B       # reverse all lanes: [3,2,1,0]
    vpextrq r10, xmm3, 0
    incq (rcx, r10, 8)
    vpextrq r10, xmm3, 1
    incq (rcx, r10, 8)

    add r8, 8
    sub r9, 8
    cmp r9, 16
    jge .Lvector_loop

    # Scalar remainder (0..15 elements)
.Lscalar_loop:
    cmp r8, rdi
    jge .Ldone
    mov r10, (rsi, r8, 8)
    incq (rcx, r10, 8)
    inc r8
    jmp .Lscalar_loop

.Ldone:
    vzeroupper                # clear upper parts of YMM registers (optional but good practice)
    ret
    .size histogram, .-histogram
