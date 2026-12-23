.text
.globl popcount
popcount:
    # rdi = n, rsi = a, rdx = counts
    xor %rax, %rax               # i = 0

.Lloop:
    cmp %rdi, %rax               # i < n ?
    jge .Ldone

    # Check if we have at least 4 remaining
    mov %rdi, %rcx
    sub %rax, %rcx               # remaining = n - i
    cmp $4, %rcx
    jl  .Lscalar                 # handle tail with scalar code

    # Load 4 elements from a[i..i+3]
    vmovdqu (%rsi,%rax,8), %ymm0

    # Popcount per 64-bit lane (manual using masks)
    # Step 1: extract each 64-bit lane
    vextracti128 $0, %ymm0, %xmm1
    vextracti128 $1, %ymm0, %xmm2

    # For each xmm register, compute popcount of two 64-bit lanes
    # Use the classic bit twiddling method for each 64-bit value

    # ---- Process xmm1 (64-bit lanes 0 and 1) ----
    # lane 0 (lower 64 bits of xmm1)
    vmovq %xmm1, %r8
    # lane 1 (upper 64 bits of xmm1)
    vpextrq $1, %xmm1, %r9

    # popcount of r8
    xor %r10d, %r10d
.Lpc_r8:
    test %r8, %r8
    jz .Lpc_r8_done
    lea -1(%r8), %rcx
    and %rcx, %r8
    inc %r10d
    jmp .Lpc_r8
.Lpc_r8_done:

    # popcount of r9
    xor %r11d, %r11d
.Lpc_r9:
    test %r9, %r9
    jz .Lpc_r9_done
    lea -1(%r9), %rcx
    and %rcx, %r9
    inc %r11d
    jmp .Lpc_r9
.Lpc_r9_done:

    # Build results for lanes 0 and 1
    mov %r10, %rcx
    shl $32, %r11
    or  %r11, %rcx              # result for first two lanes
    mov %rcx, (%rdx,%rax,8)     # store counts[0], counts[1]

    # ---- Process xmm2 (64-bit lanes 2 and 3) ----
    vmovq %xmm2, %r8
    vpextrq $1, %xmm2, %r9

    xor %r10d, %r10d
.Lpc_r8b:
    test %r8, %r8
    jz .Lpc_r8b_done
    lea -1(%r8), %rcx
    and %rcx, %r8
    inc %r10d
    jmp .Lpc_r8b
.Lpc_r8b_done:

    xor %r11d, %r11d
.Lpc_r9b:
    test %r9, %r9
    jz .Lpc_r9b_done
    lea -1(%r9), %rcx
    and %rcx, %r9
    inc %r11d
    jmp .Lpc_r9b
.Lpc_r9b_done:

    mov %r10, %rcx
    shl $32, %r11
    or  %r11, %rcx              # result for lanes 2 and 3
    mov %rcx, 8(%rdx,%rax,8)    # store counts[2], counts[3]

    add $4, %rax
    jmp .Lloop

.Lscalar:
    # Process one element at a time
    mov (%rsi,%rax,8), %r8      # load a[i]
    xor %ecx, %ecx              # count = 0
.Lcount:
    test %r8, %r8
    jz  .Lstore
    lea -1(%r8), %r9
    and %r9, %r8
    inc %rcx
    jmp .Lcount
.Lstore:
    mov %rcx, (%rdx,%rax,8)     # counts[i] = count
    inc %rax
    jmp .Lloop

.Ldone:
    ret
