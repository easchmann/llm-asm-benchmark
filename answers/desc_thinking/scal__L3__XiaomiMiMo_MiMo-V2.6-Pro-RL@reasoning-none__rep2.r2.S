    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n (long, >= 1)
    # xmm0 = a (double)
    # rsi = x (double *)

    # We process 4 doubles per iteration using ymm.
    # Broadcast a into all 4 lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # total_bytes = n * 8
    movq %rdi, %rdx
    shlq $3, %rdx         # rdx = n * 8

    # Use rcx as byte offset, start at 0
    xorq %rcx, %rcx

    # If total_bytes < 32, go straight to tail
    cmpq $32, %rdx
    jb .Ltail

.Lvloop:
    vmovupd (%rsi,%rcx), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rcx)

    addq $32, %rcx

    # if rcx + 32 <= rdx continue
    leaq 32(%rcx), %rax
    cmpq %rdx, %rax
    jbe .Lvloop

.Ltail:
    # if rcx == rdx, done
    cmpq %rcx, %rdx
    je .Ldone

    # Scalar tail using xmm (use low 64 bits of ymm1 via xmm1)
.Lsloop:
    vmovsd (%rsi,%rcx), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rcx)
    addq $8, %rcx
    cmpq %rcx, %rdx
    jne .Lsloop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
