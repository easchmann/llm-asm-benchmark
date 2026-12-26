    .file   "scal.s"
    .globl  scal
    .text
    .p2align 4

scal:
    # rdi = n
    # rsi = x
    # xmm0 = a

    # Save n in r8 (caller-saved, so safe)
    movq    rdi, r8         # r8 = n

    # If n < 4, skip vector loop
    cmpq    r8, $4
    jl      .Lscalar_start

    # Broadcast a to ymm0
    vbroadcastsd ymm0, xmm0

    # rax = n & ~3 (end of vector part)
    movq    rax, r8
    andq    rax, $-4

    # rcx = 0, index for vector loop
    xorq    rcx, rcx

.Lvector_loop:
    cmpq    rcx, rax
    jge     .Lscalar_start

    # Load 4 doubles from x + rcx*8
    vmovupd ymm1, 8(%rsi, %rcx, 1)
    # Multiply by a
    vmulpd  ymm1, ymm1, ymm0
    # Store back to x + rcx*8
    vmovupd 8(%rsi, %rcx, 1), ymm1

    addq    rcx, $4
    jmp     .Lvector_loop

.Lscalar_start:
    # rcx holds current index (either 0 if n<4, or n&~3 if vector loop ran)
    cmpq    rcx, r8
    jge     .Ldone

.Lscalar_body:
    # Load x[rcx], multiply by a (in xmm0), store back
    vmovsd  xmm1, 8(%rsi, %rcx, 1)
    vmulsd  xmm1, xmm1, xmm0
    vmovsd  8(%rsi, %rcx, 1), xmm1

    addq    rcx, $1
    cmpq    rcx, r8
    jl      .Lscalar_body

.Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
