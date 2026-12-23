.globl scal
.type scal, @function

scal:
    # System V AMD64 calling convention:
    # rdi = n (long)
    # rsi = a (double)
    # rdx = x (double *)

    # Edge case: if n <= 0, return (though problem states n >= 1)
    testq %rdi, %rdi
    jle .Lend

    # Broadcast scalar 'a' (in xmm0) to all lanes of ymm0 for AVX2 vectorization
    vmovsd %xmm0, %xmm0          # a is passed in xmm0 (rsi is integer register, but double args go to xmm registers)
    # Wait: Arguments: n in rdi, a in xmm0, x in rdx.
    # Correct register usage for System V:
    # 1st arg (n): rdi
    # 2nd arg (a): xmm0
    # 3rd arg (x): rdx

    vbroadcastsd %xmm0, %ymm0    # ymm0 = [a, a, a, a]

    # Align destination pointer (rdx) to 32-byte boundary for aligned loads/stores
    movq %rdx, %rax
    andq $31, %rax               # rax = misalignment offset (0-31)
    testq %rax, %rax
    jz .Laligned_start

    # Misaligned: calculate bytes to next 32-byte boundary
    negq %rax
    addq $32, %rax               # rax = bytes needed to align
    shrq $3, %rax                # rax = number of doubles (elements) to process scalar
    cmpq %rdi, %rax
    cmovg %rdi, %rax             # rax = min(elements_to_align, n)
    testq %rax, %rax
    jz .Laligned_start

.Lscalar_align:
    vmovsd (%rdx), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    addq $8, %rdx
    decq %rax
    jnz .Lscalar_align
    subq %rax, %rdi              # decrement n by processed count (rax is 0 here, need original count)
    # Actually, we need to subtract the count we processed.
    # We used rax as counter. Original count was in rax before loop.
    # Better: use rcx for counter.
    # Let's redo alignment logic with rcx.

    # Re-evaluating alignment block:
    # rax = misalignment bytes. rcx = elements to align.
    # We haven't clobbered rcx yet.
    # Let's restart function logic cleanly.

    # --- Restart Implementation ---

.globl scal
.type scal, @function
scal:
    # rdi = n
    # xmm0 = a
    # rdx = x

    testq %rdi, %rdi
    jle .Lend

    vbroadcastsd %xmm0, %ymm0    # ymm0 = {a, a, a, a}

    # Check alignment of x (rdx)
    movq %rdx, %rax
    andq $31, %rax
    jz .Lvector_loop             # Already aligned

    # Scalar prologue to align
    negq %rax
    addq $32, %rax               # bytes to next boundary
    shrq $3, %rax                # elements to next boundary (1 to 4)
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

    vmovapd (%rdx), %ymm1        # Aligned load
    vmulpd %ymm0, %ymm1, %ymm1
    vmovapd %ymm1, (%rdx)        # Aligned store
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
