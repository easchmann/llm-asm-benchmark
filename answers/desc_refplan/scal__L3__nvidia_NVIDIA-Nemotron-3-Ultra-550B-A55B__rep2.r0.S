.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # rsi = x (double *)
    # xmm0 = a (double)

    # Broadcast scalar 'a' to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute end index for vector loop: n & -4
    mov %rdi, %rax
    and $ -4, %rax

    # Initialize element index i = 0
    xor %rcx, %rcx

.Lvec_loop:
    cmp %rax, %rcx
    jge .Lscalar_loop

    # Load 4 doubles (256 bits) from x[i]
    vmovupd (%rsi, %rcx, 8), %ymm1
    # Multiply by a
    vmulpd %ymm0, %ymm1, %ymm1
    # Store back to x[i]
    vmovupd %ymm1, (%rsi, %rcx, 8)

    # i += 4
    add $4, %rcx
    jmp .Lvec_loop

.Lscalar_loop:
    cmp %rdi, %rcx
    jge .Ldone

    # Load scalar double from x[i]
    vmovsd (%rsi, %rcx, 8), %xmm1
    # Multiply by a (in xmm0)
    vmulsd %xmm0, %xmm1, %xmm1
    # Store back to x[i]
    vmovsd %xmm1, (%rsi, %rcx, 8)

    # i += 1
    inc %rcx
    jmp .Lscalar_loop

.Ldone:
    # Clean upper YMM state for legacy SSE code
    vzeroupper
    ret

.size scal, .-scal
