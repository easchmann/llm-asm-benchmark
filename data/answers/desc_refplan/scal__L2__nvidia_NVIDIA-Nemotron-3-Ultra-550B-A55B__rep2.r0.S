.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # rsi = x (double *)
    # xmm0 = a (double)

    # Broadcast scalar a to all four lanes of ymm0
    vbroadcastsd ymm0, xmm0

    # rax = n & -4  (last index of vector part, multiple of 4)
    mov rax, rdi
    and rax, -4

    # rcx = element index i = 0
    xor rcx, rcx

    # Vector loop: process 4 doubles per iteration (256-bit)
    cmp rax, 0
    je .Lscalar_loop
.Lvector_loop:
    vmovupd ymm1, [rsi + rcx*8]      # load 4 doubles
    vmulpd  ymm1, ymm1, ymm0         # multiply by a
    vmovupd [rsi + rcx*8], ymm1      # store 4 doubles
    add rcx, 4
    cmp rcx, rax
    jl .Lvector_loop

    # Scalar loop: process remaining 1-3 elements
.Lscalar_loop:
    cmp rcx, rdi
    jge .Ldone
    vmovsd xmm1, [rsi + rcx*8]       # load one double
    vmulsd xmm1, xmm1, xmm0          # multiply by a (low lane of xmm0)
    vmovsd [rsi + rcx*8], xmm1       # store one double
    inc rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size scal, .-scal
