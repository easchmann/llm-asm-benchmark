.globl axpy
axpy:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp

    # rdi = n, rsi = x, rdx = y, xmm0 = a

    # Compute number of AVX iterations (n / 4) and remainder (n % 4)
    movq %rdi, %rbx
    shrq $2, %rbx          # rbx = n / 4
    movq %rdi, %rbp
    andq $3, %rbp          # rbp = n % 4

    # Broadcast a into all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Main AVX loop for 4 doubles per iteration
    testq %rbx, %rbx
    jz .Ltail

.Lloop:
    vmovupd (%rsi), %ymm1        # load 4 x values
    vmovupd (%rdx), %ymm2        # load 4 y values
    vfmadd231pd %ymm1, %ymm0, %ymm2   # ymm2 = ymm0*ymm1 + ymm2
    vmovupd %ymm2, (%rdx)        # store result back to y

    addq $32, %rsi
    addq $32, %rdx
    decq %rbx
    jnz .Lloop

.Ltail:
    # Handle remaining 0-3 elements
    testq %rbp, %rbp
    jz .Ldone

    # Tail with SSE for 2 doubles if possible
    cmpq $2, %rbp
    jl .Lsingle

    # SSE: process 2 doubles
    vmovupd (%rsi), %xmm1
    vmovupd (%rdx), %xmm2
    vfmadd132pd %xmm0, %xmm2, %xmm1   # xmm1 = a*xmm1 + xmm2
    vmovupd %xmm1, (%rdx)

    addq $16, %rsi
    addq $16, %rdx
    subq $2, %rbp

.Lsingle:
    # Remaining single element if any
    testq %rbp, %rbp
    jz .Ldone

    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdx)

.Ldone:
    # Restore callee-saved registers and return
    popq %rbp
    popq %rbx
    ret
