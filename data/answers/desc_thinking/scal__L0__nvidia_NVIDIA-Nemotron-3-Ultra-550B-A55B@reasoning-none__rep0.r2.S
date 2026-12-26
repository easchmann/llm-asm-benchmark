.globl scal
.type scal, @function

scal:
    # System V AMD64 calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rdx = x (double *)

    # Edge case: if n <= 0, return (though problem states n >= 1)
    testq %rdi, %rdi
    jle .Lend

    # Broadcast scalar 'a' from xmm0 to all lanes of ymm0 for AVX2 vectorization
    vbroadcastsd %xmm0, %ymm0    # ymm0 = [a, a, a, a]

    # Check alignment of x (rdx) to 32-byte boundary
    movq %rdx, %rax
    andq $31, %rax
    jz .Lvector_loop             # Already aligned

    # Scalar prologue to align destination to 32-byte boundary
    negq %rax
    addq $32, %rax               # rax = bytes needed to reach next 32-byte boundary
    shrq $3, %rax                # rax = number of doubles (elements) to process (1 to 4)
    cmpq %rdi, %rax
    cmova %rdi, %rax             # rax = min(elements_to_align, n)
    movq %rax, %rcx              # rcx = loop counter
    subq %rax, %rdi              # n -= count

.Lscalar_prologue:
    vmovsd (%rdx), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    addq $8, %rdx
    decq %rcx
    jnz .Lscalar_prologue

    testq %rdi, %rdi
    jz .Lend

.Lvector_loop:
    # Process 4 doubles per iteration (ymm = 32 bytes)
    cmpq $4, %rdi
    jl .Lscalar_epilogue

    vmovupd (%rdx), %ymm1        # Unaligned load
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)        # Unaligned store
    addq $32, %rdx
    subq $4, %rdi
    jmp .Lvector_loop

.Lscalar_epilogue:
    testq %rdi, %rdi
    jz .Lend
    vmovsd (%rdx), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    addq $8, %rdx
    decq %rdi
    jnz .Lscalar_epilogue

.Lend:
    vzeroupper                   # Good practice before returning to legacy SSE code
    ret

.size scal, .-scal
