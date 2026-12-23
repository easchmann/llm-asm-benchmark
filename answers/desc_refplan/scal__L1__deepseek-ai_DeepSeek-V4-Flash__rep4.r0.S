.globl scal
.text

scal:
    # System V: rdi = n, rsi = x, xmm0 = a
    # Broadcast a to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute end of vector part: rax = n & ~3
    movq %rdi, %rax
    andq $-4, %rax      # n - (n % 4)

    # rcx = 0 (loop index)
    xorl %ecx, %ecx

    # Check if vector part is empty
    testq %rax, %rax
    jz scalar_loop

vector_loop:
    # Check index < rax
    cmpq %rax, %rcx
    jge scalar_loop

    # Load 4 doubles
    vmovupd (%rsi,%rcx,8), %ymm1
    # Multiply by a
    vmulpd %ymm0, %ymm1, %ymm1
    # Store back
    vmovupd %ymm1, (%rsi,%rcx,8)

    # i += 4
    addq $4, %rcx
    jmp vector_loop

scalar_loop:
    # rcx already holds current index (either 0 or rax if vector loop ran)
    cmpq %rdi, %rcx
    jge done

    # Load scalar
    vmovsd (%rsi,%rcx,8), %xmm1
    # Multiply (uses low lane of ymm0)
    vmulsd %xmm0, %xmm1, %xmm1
    # Store
    vmovsd %xmm1, (%rsi,%rcx,8)

    incq %rcx
    jmp scalar_loop

done:
    # Clear upper bits of YMM registers to avoid AVX-SSE transition penalty
    vzeroupper
    ret
