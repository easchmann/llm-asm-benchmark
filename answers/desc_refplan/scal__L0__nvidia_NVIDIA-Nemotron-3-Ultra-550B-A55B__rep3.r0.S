.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # rsi = x (double *)
    # xmm0 = a (double)

    # Broadcast scalar a to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # rax = n rounded down to multiple of 4 (end index for vector loop)
    movq %rdi, %rax
    andq $-4, %rax

    # rcx = element index i, start at 0
    xorq %rcx, %rcx

.Lvector_loop:
    # Check if i < vector_end
    cmpq %rax, %rcx
    jge .Lscalar_loop

    # Load 4 doubles (unaligned)
    vmovupd (%rsi, %rcx, 8), %ymm1
    # Multiply by broadcasted a
    vmulpd %ymm0, %ymm1, %ymm1
    # Store 4 doubles (unaligned)
    vmovupd %ymm1, (%rsi, %rcx, 8)

    # i += 4
    addq $4, %rcx
    jmp .Lvector_loop

.Lscalar_loop:
    # Check if i < n
    cmpq %rdi, %rcx
    jge .Ldone

    # Load single double
    vmovsd (%rsi, %rcx, 8), %xmm1
    # Multiply by a (low lane of xmm0)
    vmulsd %xmm0, %xmm1, %xmm1
    # Store single double
    vmovsd %xmm1, (%rsi, %rcx, 8)

    # i += 1
    incq %rcx
    jmp .Lscalar_loop

.Ldone:
    # Clean upper YMM state for legacy SSE callers
    vzeroupper
    ret

.size scal, .-scal
