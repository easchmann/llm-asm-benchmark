.section .text
.global histogram
.type histogram, @function

histogram:
    # Arguments per System V AMD64 ABI:
    # rdi = n (long)
    # rsi = data (const long *)
    # rdx = nbins (long)
    # rcx = hist (long *)

    # Initialize hist[0..nbins-1] to 0 using AVX2 (256-bit) stores: 4 longs per instruction.
    mov     %rdx, %r8           # r8 = nbins
    xor     %r9, %r9            # r9 = index i
    vpxor   %ymm0, %ymm0, %ymm0 # ymm0 = 256-bit zero (four 64-bit zeros)

init_loop:
    cmp     %r8, %r9
    jae     init_done
    vmovdqu %ymm0, (%rcx,%r9,8) # store 4 zeros to hist[i..i+3]
    add     $4, %r9
    jmp     init_loop

init_done:
    # Vectorized histogram loop: process 4 elements per iteration.
    # We'll load 4 indices from data, gather 4 counts from hist (using scalar loads),
    # increment, and store back (using scalar stores).
    mov     %rdi, %r8           # r8 = n
    xor     %r9, %r9            # r9 = index i (element index in data)
    vpxor   %ymm1, %ymm1, %ymm1 # ymm1 = zero
    vmovd   $1, %xmm2           # xmm2 = 1 (in low 32 bits)
    vpbroadcastq %xmm2, %ymm2   # ymm2 = {1,1,1,1} (increment vector, unused but kept for structure)

vec_loop:
    cmp     %r8, %r9
    jae     vec_done

    # Load 4 indices from data[i..i+3] into ymm3
    vmovdqu (%rsi,%r9,8), %ymm3

    # Extract the four 64-bit indices to GPRs
    vmovq   %xmm3, %rax         # index 0
    vpextrq $1, %xmm3, %r10     # index 1
    vpextrq $2, %xmm3, %r11     # index 2
    vpextrq $3, %xmm3, %r12     # index 3

    # Gather 4 counts from hist using scalar loads
    mov     (%rcx,%rax,8), %r13     # count 0
    mov     (%rcx,%r10,8), %r14     # count 1
    mov     (%rcx,%r11,8), %r15     # count 2
    mov     (%rcx,%r12,8), %rbp     # count 3

    # Increment counts
    inc     %r13
    inc     %r14
    inc     %r15
    inc     %rbp

    # Scatter updated counts back to hist using scalar stores
    mov     %r13, (%rcx,%rax,8)
    mov     %r14, (%rcx,%r10,8)
    mov     %r15, (%rcx,%r11,8)
    mov     %rbp, (%rcx,%r12,8)

    add     $4, %r9
    jmp     vec_loop

vec_done:
    # Handle remaining elements (n % 4) with scalar loop
    mov     %rdi, %r8           # n
    sub     %r9, %r8            # r8 = remaining
    test    %r8, %r8
    jz      done

scalar_loop:
    mov     (%rsi,%r9,8), %rax  # load data[i]
    inc     (%rcx,%rax,8)       # hist[data[i]]++
    inc     %r9
    dec     %r8
    jnz     scalar_loop

done:
    vzeroupper
    ret

.size histogram, .-histogram
