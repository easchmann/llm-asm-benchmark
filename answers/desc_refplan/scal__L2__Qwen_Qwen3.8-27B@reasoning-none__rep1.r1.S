    .file   "scal.s"
    .globl  scal
    .text
    .p2align 4

scal:
    # rdi = n
    # rsi = x
    # xmm0 = a

    # Move n to rcx (we'll use it as the loop counter)
    mov     rdi, rcx

    # Check if n < 4, if so skip vector part
    cmp     rcx, 4
    jle     .Lscalar_loop

    # Vector part: process 4 doubles at a time using AVX
    # Broadcast a to ymm0
    vmovq   xmm0, xmm0           # Ensure only the low 64 bits are used (a is already in xmm0)
    vmovq   ymm0, xmm0           # ymm0 low 64 bits = a, rest zero (actually just copies xmm0 to ymm0)
    vbroadcastsd ymm0, ymm0     # Broadcast a to all 4 lanes of ymm0

    # Compute n & ~3 for the vector loop limit
    mov     rax, rcx
    and     rax, -4               # rax = n & ~3 (largest multiple of 4 <= n)

.Lvector_loop:
    cmp     rcx, rax
    jge     .Lscalar_loop

    # Load 4 doubles from x + rcx*8
    vmovupd ymm1, (%rsi, %rcx, 8)
    vmulpd  ymm1, ymm1, ymm0
    vmovupd (%rsi, %rcx, 8), ymm1

    add     rcx, 4
    jmp     .Lvector_loop

.Lscalar_loop:
    # Process remaining elements one by one
    cmp     rcx, rdi
    jge     .Ldone

.Lscalar_body:
    vmulsd  xmm0, (%rsi, %rcx, 8), xmm0
    vmovsd  (%rsi, %rcx, 8), xmm0
    inc     rcx
    cmp     rcx, rdi
    jl      .Lscalar_body

.Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
