    .file   "scal.s"
    .globl  scal
    .text
    .p2align 4

scal:
    # rdi = n
    # rsi = x
    # xmm0 = a

    # Save n in r8 (caller-saved, so safe)
    mov     rdi, r8         # r8 = n

    # Save scalar a to [rsp-8] for broadcasting
    # rsp is 16-byte aligned at function entry per System V ABI
    movsd   -8(%rsp), xmm0

    # If n < 4, skip vector loop
    cmp     r8, $4
    jl      .Lscalar_start

    # Broadcast a from memory to ymm0
    vbroadcastsd ymm0, -8(%rsp)

    # rax = n & ~3 (end of vector part)
    mov     rax, r8
    and     rax, -4

    # rcx = 0, index for vector loop
    xor     rcx, rcx

.Lvector_loop:
    cmp     rcx, rax
    jge     .Lscalar_start

    # Load 4 doubles from x + rcx*8
    vmovupd ymm1, 8*(%rcx, %rsi)
    # Actually, need to be careful with addressing
    # Let's use: [rsi + rcx*8]
    vmulpd  ymm1, ymm1, ymm0
    vmovupd 8*(%rcx, %rsi), ymm1

    add     rcx, $4
    jmp     .Lvector_loop

.Lscalar_start:
    # rcx holds current index (either 0 if n<4, or n&~3 if vector loop ran)
    cmp     rcx, r8
    jge     .Ldone

.Lscalar_body:
    # Load x[rcx], multiply by a (in xmm0), store back
    vmovsd  xmm1, 8*(%rcx, %rsi)
    vmulsd  xmm1, xmm1, xmm0
    vmovsd  8*(%rcx, %rsi), xmm1

    add     rcx, $1
    cmp     rcx, r8
    jl      .Lscalar_body

.Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
