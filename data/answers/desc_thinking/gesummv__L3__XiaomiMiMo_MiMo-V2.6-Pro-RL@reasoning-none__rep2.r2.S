    .text
    .globl gesummv
gesummv:
    # System V Calling Convention:
    # rdi  = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi  = A (const double*)
    # rdx  = B (const double*)
    # rcx  = tmp (double*)
    # r8   = x (const double*)
    # r9   = y (double*)

    # Broadcast alpha and beta into YMM registers
    vbroadcastsd ymm5, xmm0   # ymm5 = [alpha, alpha, alpha, alpha]
    vbroadcastsd ymm6, xmm1   # ymm6 = [beta, beta, beta, beta]

    # Calculate the index limit for 4-element vector loop chunks
    mov r10, rdi
    shr r10, 2                # r10 = n / 4

    # Exit early if n < 4
    test r10, r10
    jz .Lscalar_loop

.Lvector_loop:
    # Decrement chunk counter
    dec r10

    # Calculate array offsets based on chunk index
    # offset_bytes = r10 * 32 (4 doubles * 8 bytes)
    mov rax, r10
    shl rax, 5

    # Compute z = alpha * A * x
    vmovupd ymm2, XMMWORD PTR [rsi + rax]   # ymm2 = A chunk
    vmovupd ymm3, XMMWORD PTR [r8 + rax]    # ymm3 = x chunk
    vmulpd  ymm2, ymm2, ymm3                # ymm2 = A * x
    vmulpd  ymm2, ymm2, ymm5                # ymm2 = alpha * A * x

    # Store intermediate result to tmp
    vmovupd XMMWORD PTR [rcx + rax], ymm2   # tmp = ymm2

    # Compute u = beta * B * x
    vmovupd ymm3, XMMWORD PTR [rdx + rax]   # ymm3 = B chunk
    vmovupd ymm4, XMMWORD PTR [r8 + rax]    # ymm4 = x chunk
    vmulpd  ymm3, ymm3, ymm4                # ymm3 = B * x
    vmulpd  ymm3, ymm3, ymm6                # ymm3 = beta * B * x

    # Compute y = z + u
    vaddpd  ymm2, ymm2, ymm3                # ymm2 = tmp + u
    vmovupd XMMWORD PTR [r9 + rax], ymm2    # y[i] = ymm2

    test r10, r10
    jnz .Lvector_loop

.Lscalar_loop:
    # Calculate vectorized element count: (n / 4) * 4
    mov r10, rdi
    shr r10, 2
    shl r10, 2               # r10 = i (start index for tail)

.Lscalar_iter:
    cmp r10, rdi
    jge .Ldone

    mov rax, r10
    shl rax, 3               # rax = i * 8 (byte offset)

    # Compute scalar z = alpha * A[i] * x[i]
    movsd xmm2, REAL8 PTR [rsi + rax]    # xmm2 = A[i]
    movsd xmm3, REAL8 PTR [r8 + rax]     # xmm3 = x[i]
    mulsd xmm2, xmm3                     # xmm2 = A[i] * x[i]
    mulsd xmm2, xmm0                     # xmm2 = alpha * A[i] * x[i]
    movsd REAL8 PTR [rcx + rax], xmm2    # tmp[i] = z

    # Compute scalar u = beta * B[i] * x[i]
    movsd xmm3, REAL8 PTR [rdx + rax]    # xmm3 = B[i]
    movsd xmm4, REAL8 PTR [r8 + rax]     # xmm4 = x[i]
    mulsd xmm3, xmm4                     # xmm3 = B[i] * x[i]
    mulsd xmm3, xmm1                     # xmm3 = beta * B[i] * x[i]

    # Compute scalar y = z + u
    addsd xmm2, xmm3                     # xmm2 = z + u
    movsd REAL8 PTR [r9 + rax], xmm2     # y[i] = result

    inc r10
    jmp .Lscalar_iter

.Ldone:
    vzeroupper
    ret
